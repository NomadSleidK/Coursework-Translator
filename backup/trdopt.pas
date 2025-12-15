unit TrdOpt;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Triads;

procedure OptimizeConvolution(TriadList: TTriadList);
procedure OptimizeSame(TriadList: TTriadList);

implementation

{ Вспомогательная процедура: Удаление NOP (пустых операций) и пересчет ссылок }
procedure RemoveNoOps(TriadList: TTriadList);
var
  Map: array of Integer; // Карта соответствия: СтарыйИндекс -> НовыйИндекс
  i: Integer;
  NewCount: Integer;
  Triad: TTriad;
begin
  if TriadList.Count = 0 then Exit;

  // 1. Строим карту переадресации (Map)
  SetLength(Map, TriadList.Count + 1); // +1 для ссылок "в конец программы"
  NewCount := 0;

  // Прямой проход: назначаем новые индексы живым триадам
  for i := 0 to TriadList.Count - 1 do
  begin
    if TriadList.Triads[i].TriadType <> TRD_NONE then
    begin
      Map[i] := NewCount;
      Inc(NewCount);
    end
    else
      Map[i] := -1; // Помечаем как удаленный
  end;
  // Ссылка на конец старого списка ведет в конец нового списка
  Map[TriadList.Count] := NewCount;

  // Обратный проход: корректируем ссылки, попадающие на удаленные NOP
  // Если прыжок вел на NOP, он должен вести на следующую живую инструкцию
  for i := TriadList.Count - 1 downto 0 do
  begin
    if Map[i] = -1 then
      Map[i] := Map[i+1];
  end;

  // 2. Обновляем все ссылки внутри оставшихся триад
  for i := 0 to TriadList.Count - 1 do
  begin
    Triad := TriadList.Triads[i];
    if Triad.TriadType = TRD_NONE then Continue;

    // А) Обновляем ссылки на другие триады (OpType = OP_LINK)
    if (Triad.Operands[0] <> nil) and (Triad.Operands[0].OpType = OP_LINK) then
      Triad.Operands[0].TriadNum := Map[Triad.Operands[0].TriadNum];

    if (Triad.Operands[1] <> nil) and (Triad.Operands[1].OpType = OP_LINK) then
      Triad.Operands[1].TriadNum := Map[Triad.Operands[1].TriadNum];

    // Б) Обновляем цели переходов (JMP/IF), хранящиеся как CONST индексы

    // Для IF цель прыжка находится во втором операнде (Operands[1])
    if (Triad.TriadType = TRD_IF) then
    begin
      if (Triad.Operands[1] <> nil) and (Triad.Operands[1].OpType = OP_CONST) then
      begin
        if (Triad.Operands[1].ConstVal >= 0) and (Triad.Operands[1].ConstVal < Length(Map)) then
          Triad.Operands[1].ConstVal := Map[Triad.Operands[1].ConstVal];
      end;
    end;

    // Для JMP цель прыжка находится в ПЕРВОМ операнде (Operands[0])
    if (Triad.TriadType = TRD_JMP) then
    begin
      if (Triad.Operands[0] <> nil) and (Triad.Operands[0].OpType = OP_CONST) then
      begin
        if (Triad.Operands[0].ConstVal >= 0) and (Triad.Operands[0].ConstVal < Length(Map)) then
          Triad.Operands[0].ConstVal := Map[Triad.Operands[0].ConstVal];
      end;
    end;
  end;

  // 3. Удаляем NOP физически (с конца, чтобы не сбить индексы)
  for i := TriadList.Count - 1 downto 0 do
  begin
    if TriadList.Triads[i].TriadType = TRD_NONE then
    begin
      TriadList.Triads[i].Free; // Освобождаем память
      TriadList.Delete(i);
    end;
  end;

  // 4. Добавляем ОДИН NOP в конец как точку выхода
  TriadList.Add(TTriad.Create(TRD_NONE, nil, nil));
end;


{ ----------------------------------------------------------------------
  Pass 1: Constant Folding (Свертка)
  ---------------------------------------------------------------------- }
procedure OptimizeConvolution(TriadList: TTriadList);
var
  i: Integer;
  Triad: TTriad;
  Res: Integer;
  IsConst1, IsConst2: Boolean;
begin
  for i := 0 to TriadList.Count - 1 do
  begin
    Triad := TriadList.Triads[i];
    if (Triad.TriadType = TRD_C) or (Triad.TriadType = TRD_SAME) then Continue;

    // 1. Разрешаем ссылки на константы (TRD_C)
    // Op1
    if (Triad.Operands[0] <> nil) and (Triad.Operands[0].OpType = OP_LINK) then
    begin
      if (Triad.Operands[0].TriadNum < i) and
         (TriadList.Triads[Triad.Operands[0].TriadNum].TriadType = TRD_C) then
      begin
        Triad.Operands[0].OpType := OP_CONST;
        Triad.Operands[0].ConstVal := TriadList.Triads[Triad.Operands[0].TriadNum].Operands[0].ConstVal;
      end;
    end;

    // Op2
    if (Triad.Operands[1] <> nil) and (Triad.Operands[1].OpType = OP_LINK) then
    begin
      if (Triad.Operands[1].TriadNum < i) and
         (TriadList.Triads[Triad.Operands[1].TriadNum].TriadType = TRD_C) then
      begin
        Triad.Operands[1].OpType := OP_CONST;
        Triad.Operands[1].ConstVal := TriadList.Triads[Triad.Operands[1].TriadNum].Operands[0].ConstVal;
      end;
    end;

    // 2. Вычисляем выражение, если оба операнда константы
    IsConst1 := (Triad.Operands[0] <> nil) and (Triad.Operands[0].OpType = OP_CONST);
    IsConst2 := (Triad.Operands[1] <> nil) and (Triad.Operands[1].OpType = OP_CONST);

    if IsConst1 and IsConst2 then
    begin
      Res := -999;
      case Triad.TriadType of
        TRD_LESS:    if Triad.Operands[0].ConstVal < Triad.Operands[1].ConstVal then Res := 1 else Res := 0;
        TRD_GREATER: if Triad.Operands[0].ConstVal > Triad.Operands[1].ConstVal then Res := 1 else Res := 0;
        TRD_EQUAL:   if Triad.Operands[0].ConstVal = Triad.Operands[1].ConstVal then Res := 1 else Res := 0;
      end;

      if Res <> -999 then
      begin
        Triad.TriadType := TRD_C;
        Triad.Operands[0].OpType := OP_CONST;
        Triad.Operands[0].ConstVal := Res;
        Triad.Operands[1].OpType := OP_CONST;
        Triad.Operands[1].ConstVal := 0;
      end;
    end;

    // 3. Оптимизация IF с известным условием
    if (Triad.TriadType = TRD_IF) and IsConst1 then
    begin
      if Triad.Operands[0].ConstVal <> 0 then
      begin
        // Условие Истина (True): IF не срабатывает, идем дальше. Превращаем в NOP.
        Triad.TriadType := TRD_NONE;
      end
      else
      begin
        // Условие Ложь (False): всегда прыгаем. Превращаем в JMP.
        Triad.TriadType := TRD_JMP;

        // ВАЖНО: У IF адрес прыжка лежит в Operands[1].
        // У JMP адрес прыжка должен лежать в Operands[0].
        // Нужно перенести адрес:
        Triad.Operands[0].OpType := OP_CONST;
        Triad.Operands[0].ConstVal := Triad.Operands[1].ConstVal;

        // Второй операнд для JMP не нужен (ставим 0)
        Triad.Operands[1].ConstVal := 0;
      end;
    end;
  end;

  // 4. Сжатие списка (удаление TRD_NONE и пересчет адресов)
  RemoveNoOps(TriadList);
end;

{ ----------------------------------------------------------------------
  Pass 2: Common Subexpression Elimination (Same)
  ---------------------------------------------------------------------- }
procedure OptimizeSame(TriadList: TTriadList);
var
  i, j: Integer;
  Triad, PrevTriad: TTriad;
  Found: Boolean;
begin
  for i := 0 to TriadList.Count - 1 do
  begin
    Triad := TriadList.Triads[i];

    // Пропускаем управляющие конструкции.
    // TRD_ASSIGN удален из исключений, чтобы оптимизировать повторяющиеся "a := b"
    if Triad.TriadType in [TRD_JMP, TRD_IF, TRD_SAME, TRD_NONE] then Continue;

    // 1. Разрешаем ссылки на SAME (цепочки same -> same)
    for j := 0 to 1 do
    begin
      if (Triad.Operands[j] <> nil) and (Triad.Operands[j].OpType = OP_LINK) then
      begin
        if (Triad.Operands[j].TriadNum < i) and
           (TriadList.Triads[Triad.Operands[j].TriadNum].TriadType = TRD_SAME) then
        begin
          // Ссылаемся на оригинал, на который ссылается SAME
          Triad.Operands[j].TriadNum := TriadList.Triads[Triad.Operands[j].TriadNum].Operands[0].TriadNum;
        end;
      end;
    end;

    // 2. Ищем дубликаты
    Found := False;
    for j := 0 to i - 1 do
    begin
      PrevTriad := TriadList.Triads[j];

      // Не сравниваем с пустыми или уже свернутыми
      if PrevTriad.TriadType in [TRD_SAME, TRD_NONE] then Continue;

      // Полное совпадение типа и обоих операндов
      if (Triad.TriadType = PrevTriad.TriadType) and
         Triad.Operands[0].IsEqual(PrevTriad.Operands[0]) and
         Triad.Operands[1].IsEqual(PrevTriad.Operands[1]) then
      begin
        // Нашли дубликат -> превращаем текущую в SAME
        Triad.TriadType := TRD_SAME;

        // Первый операнд - ссылка на оригинальную триаду
        Triad.Operands[0].OpType := OP_LINK;
        Triad.Operands[0].TriadNum := j;

        // Второй операнд - пустышка
        Triad.Operands[1].OpType := OP_CONST;
        Triad.Operands[1].ConstVal := 0;

        Found := True;
        Break;
      end;
    end;
  end;
end;

end.

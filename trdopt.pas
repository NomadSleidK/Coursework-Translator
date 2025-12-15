unit TrdOpt;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Triads;

procedure OptimizeConvolution(TriadList: TTriadList);
procedure OptimizeSame(TriadList: TTriadList);
// Новая процедура для финальной очистки
procedure OptimizeCleanup(TriadList: TTriadList);

implementation

{ Вспомогательная процедура: Удаление NOP (пустых операций) и пересчет ссылок }
{ Примечание: Эта процедура использовалась локально, новая OptimizeCleanup делает то же самое, но агрессивнее }
procedure RemoveNoOps(TriadList: TTriadList);
var
  Map: array of Integer;
  i: Integer;
  NewCount: Integer;
  Triad: TTriad;
begin
  // (Код RemoveNoOps оставляем как был для совместимости с OptimizeConvolution,
  //  но для 4-й колонки мы используем OptimizeCleanup ниже)
  if TriadList.Count = 0 then Exit;
  SetLength(Map, TriadList.Count + 1);
  NewCount := 0;
  for i := 0 to TriadList.Count - 1 do
  begin
    if TriadList.Triads[i].TriadType <> TRD_NONE then
    begin
      Map[i] := NewCount;
      Inc(NewCount);
    end
    else
      Map[i] := -1;
  end;
  Map[TriadList.Count] := NewCount;
  for i := TriadList.Count - 1 downto 0 do
    if Map[i] = -1 then Map[i] := Map[i+1];

  for i := 0 to TriadList.Count - 1 do
  begin
    Triad := TriadList.Triads[i];
    if Triad.TriadType = TRD_NONE then Continue;
    if (Triad.Operands[0] <> nil) and (Triad.Operands[0].OpType = OP_LINK) then
      Triad.Operands[0].TriadNum := Map[Triad.Operands[0].TriadNum];
    if (Triad.Operands[1] <> nil) and (Triad.Operands[1].OpType = OP_LINK) then
      Triad.Operands[1].TriadNum := Map[Triad.Operands[1].TriadNum];
    if (Triad.TriadType = TRD_IF) and (Triad.Operands[1] <> nil) and (Triad.Operands[1].OpType = OP_CONST) then
        if (Triad.Operands[1].ConstVal >= 0) and (Triad.Operands[1].ConstVal < Length(Map)) then
          Triad.Operands[1].ConstVal := Map[Triad.Operands[1].ConstVal];
    if (Triad.TriadType = TRD_JMP) and (Triad.Operands[0] <> nil) and (Triad.Operands[0].OpType = OP_CONST) then
        if (Triad.Operands[0].ConstVal >= 0) and (Triad.Operands[0].ConstVal < Length(Map)) then
          Triad.Operands[0].ConstVal := Map[Triad.Operands[0].ConstVal];
  end;
  for i := TriadList.Count - 1 downto 0 do
  begin
    if TriadList.Triads[i].TriadType = TRD_NONE then
    begin
      TriadList.Triads[i].Free;
      TriadList.Delete(i);
    end;
  end;
  TriadList.Add(TTriad.Create(TRD_NONE, nil, nil));
end;

{ ----------------------------------------------------------------------
  OptimizeCleanup: Удаляет TRD_NONE и TRD_SAME, пересчитывает ссылки
  ---------------------------------------------------------------------- }
procedure OptimizeCleanup(TriadList: TTriadList);
var
  Map: array of Integer; // Карта: СтарыйИндекс -> НовыйИндекс
  i: Integer;
  NewCount: Integer;
  Triad: TTriad;
begin
  if TriadList.Count = 0 then Exit;

  // 1. Строим карту. Удаляем (пропускаем) TRD_NONE и TRD_SAME
  SetLength(Map, TriadList.Count + 1);
  NewCount := 0;

  for i := 0 to TriadList.Count - 1 do
  begin
    // Оставляем только "живые" триады. SAME и NONE считаем мусором.
    if not (TriadList.Triads[i].TriadType in [TRD_NONE, TRD_SAME]) then
    begin
      Map[i] := NewCount;
      Inc(NewCount);
    end
    else
      Map[i] := -1; // Помечаем удаленным
  end;
  // Конец файла
  Map[TriadList.Count] := NewCount;

  // Если ссылка вела на удаленную триаду, переносим её на следующую живую
  for i := TriadList.Count - 1 downto 0 do
  begin
    if Map[i] = -1 then
      Map[i] := Map[i+1];
  end;

  // 2. Обновляем ссылки внутри оставшихся триад
  for i := 0 to TriadList.Count - 1 do
  begin
    Triad := TriadList.Triads[i];
    // Пропускаем те, что будем удалять
    if Triad.TriadType in [TRD_NONE, TRD_SAME] then Continue;

    // А) Ссылки операндов (OP_LINK)
    if (Triad.Operands[0] <> nil) and (Triad.Operands[0].OpType = OP_LINK) then
      Triad.Operands[0].TriadNum := Map[Triad.Operands[0].TriadNum];

    if (Triad.Operands[1] <> nil) and (Triad.Operands[1].OpType = OP_LINK) then
      Triad.Operands[1].TriadNum := Map[Triad.Operands[1].TriadNum];

    // Б) Адреса прыжков (JMP/IF) - хранятся в OP_CONST
    if (Triad.TriadType = TRD_IF) then
    begin
      if (Triad.Operands[1] <> nil) and (Triad.Operands[1].OpType = OP_CONST) then
      begin
        if (Triad.Operands[1].ConstVal >= 0) and (Triad.Operands[1].ConstVal < Length(Map)) then
          Triad.Operands[1].ConstVal := Map[Triad.Operands[1].ConstVal];
      end;
    end;

    if (Triad.TriadType = TRD_JMP) then
    begin
      if (Triad.Operands[0] <> nil) and (Triad.Operands[0].OpType = OP_CONST) then
      begin
        if (Triad.Operands[0].ConstVal >= 0) and (Triad.Operands[0].ConstVal < Length(Map)) then
          Triad.Operands[0].ConstVal := Map[Triad.Operands[0].ConstVal];
      end;
    end;
  end;

  // 3. Физическое удаление
  for i := TriadList.Count - 1 downto 0 do
  begin
    if TriadList.Triads[i].TriadType in [TRD_NONE, TRD_SAME] then
    begin
      TriadList.Triads[i].Free;
      TriadList.Delete(i);
    end;
  end;

  // 4. Точка выхода
  TriadList.Add(TTriad.Create(TRD_NONE, nil, nil));
end;

procedure OptimizeConvolution(TriadList: TTriadList);
var
  i: Integer;
  Triad: TTriad;
  Res: Integer;
  IsConst1, IsConst2: Boolean;
begin
  // [Здесь остается старый код OptimizeConvolution из вашего файла]
  // ... (для краткости не дублирую, используйте код из вашего trdopt.pas)
  // ВАЖНО: Убедитесь, что внутри OptimizeConvolution вызывается RemoveNoOps(TriadList);

  // Ниже приведен полный код тела процедуры для точности, если вы заменяете файл целиком:
  for i := 0 to TriadList.Count - 1 do
  begin
    Triad := TriadList.Triads[i];
    if (Triad.TriadType = TRD_C) or (Triad.TriadType = TRD_SAME) then Continue;

    if (Triad.Operands[0] <> nil) and (Triad.Operands[0].OpType = OP_LINK) then
    begin
      if (Triad.Operands[0].TriadNum < i) and
         (TriadList.Triads[Triad.Operands[0].TriadNum].TriadType = TRD_C) then
      begin
        Triad.Operands[0].OpType := OP_CONST;
        Triad.Operands[0].ConstVal := TriadList.Triads[Triad.Operands[0].TriadNum].Operands[0].ConstVal;
      end;
    end;

    if (Triad.Operands[1] <> nil) and (Triad.Operands[1].OpType = OP_LINK) then
    begin
      if (Triad.Operands[1].TriadNum < i) and
         (TriadList.Triads[Triad.Operands[1].TriadNum].TriadType = TRD_C) then
      begin
        Triad.Operands[1].OpType := OP_CONST;
        Triad.Operands[1].ConstVal := TriadList.Triads[Triad.Operands[1].TriadNum].Operands[0].ConstVal;
      end;
    end;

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

    if (Triad.TriadType = TRD_IF) and IsConst1 then
    begin
      if Triad.Operands[0].ConstVal <> 0 then
        Triad.TriadType := TRD_NONE
      else
      begin
        Triad.TriadType := TRD_JMP;
        Triad.Operands[0].OpType := OP_CONST;
        Triad.Operands[0].ConstVal := Triad.Operands[1].ConstVal;
        Triad.Operands[1].ConstVal := 0;
      end;
    end;
  end;
  RemoveNoOps(TriadList);
end;

procedure OptimizeSame(TriadList: TTriadList);
var
  i, j: Integer;
  Triad, PrevTriad: TTriad;
  Found: Boolean;
begin
  for i := 0 to TriadList.Count - 1 do
  begin
    Triad := TriadList.Triads[i];
    if Triad.TriadType in [TRD_JMP, TRD_IF, TRD_SAME, TRD_NONE] then Continue;

    for j := 0 to 1 do
    begin
      if (Triad.Operands[j] <> nil) and (Triad.Operands[j].OpType = OP_LINK) then
      begin
        if (Triad.Operands[j].TriadNum < i) and
           (TriadList.Triads[Triad.Operands[j].TriadNum].TriadType = TRD_SAME) then
        begin
          Triad.Operands[j].TriadNum := TriadList.Triads[Triad.Operands[j].TriadNum].Operands[0].TriadNum;
        end;
      end;
    end;

    Found := False;
    for j := 0 to i - 1 do
    begin
      PrevTriad := TriadList.Triads[j];
      if PrevTriad.TriadType in [TRD_SAME, TRD_NONE] then Continue;
      if (Triad.TriadType = PrevTriad.TriadType) and
         Triad.Operands[0].IsEqual(PrevTriad.Operands[0]) and
         Triad.Operands[1].IsEqual(PrevTriad.Operands[1]) then
      begin
        Triad.TriadType := TRD_SAME;
        Triad.Operands[0].OpType := OP_LINK;
        Triad.Operands[0].TriadNum := j;
        Triad.Operands[1].OpType := OP_CONST;
        Triad.Operands[1].ConstVal := 0;
        Found := True;
        Break;
      end;
    end;
  end;
end;

end.

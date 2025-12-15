unit LexAuto;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, LexType, LexElem;

function AnalyzeSource(Source: TStringList; LexemeList: TList; out ErrorMessage: string): Boolean;

implementation

type
  TState = (stStart, stIdentifier, stRomanNum, stColon, stComment);

function IsRomanDigit(C: Char): Boolean;
begin
  Result := UpCase(C) in ['I', 'V', 'X', 'L', 'C', 'D', 'M'];
end;

function IsIdentifierStart(C: Char): Boolean;
begin
  // Исключаем римские цифры ('I', 'V', 'X', 'L', 'C', 'D', 'M'), чтобы дать им приоритет для lexRomanNum
  // Оставляем все остальные буквы и '_'
  Result := (UpCase(C) in ['A'..'H', 'J'..'N', 'O'..'W', 'Y', 'Z']) or (C = '_');
end;

function IsIdentifierChar(C: Char): Boolean;
begin
  Result := (UpCase(C) in ['A'..'Z', '0'..'9']) or (C = '_');
end;

function IsValidRomanNumeral(const S: string): Boolean;
var
  i: Integer;
  ValidChars: Boolean;
begin
  if S = '' then Exit(False);

  // Проверяем, что все символы - римские цифры
  ValidChars := True;
  for i := 1 to Length(S) do
    if not IsRomanDigit(S[i]) then
    begin
      ValidChars := False;
      Break;
    end;

  if not ValidChars then Exit(False);

  // Упрощенная проверка (можно расширить при необходимости)
  Result := True;
end;

function IdentifyKeyword(const Ident: string): TLexType;
begin
  case LowerCase(Ident) of
    'if': Result := lexIf;
    'then': Result := lexThen;
    'else': Result := lexElse;
  else
    Result := lexIdentifier;
  end;
end;

function AnalyzeSource(Source: TStringList; LexemeList: TList; out ErrorMessage: string): Boolean;
var
  State: TState;
  CurrentLine, CurrentPos: Integer;
  CurrentLexeme: string;
  C: Char;
  i, j: Integer;

  procedure AddLexeme(LexType: TLexType; Value: string = '');
  begin
    if Value = '' then Value := CurrentLexeme;
    LexemeList.Add(TLexeme.Create(LexType, Value, CurrentLine, CurrentPos - Length(CurrentLexeme)));
    CurrentLexeme := '';
  end;

  procedure ProcessCurrentLexeme;
  begin
    if CurrentLexeme = '' then Exit;

    case State of
      stIdentifier:
        begin
          AddLexeme(IdentifyKeyword(LowerCase(CurrentLexeme)));
        end;
      stRomanNum:
        begin
          if IsValidRomanNumeral(CurrentLexeme) then
            AddLexeme(lexRomanNum)
          else
            AddLexeme(lexIdentifier); // Если не валидное римское число, то идентификатор
        end;
      stColon:
        begin
          AddLexeme(lexAssign, ':=');
        end;
    end;
    State := stStart;
  end;

begin
  Result := True;
  ErrorMessage := '';
  State := stStart;
  CurrentLexeme := '';

  for i := 0 to Source.Count - 1 do
  begin
    j := 1;
    CurrentLine := i + 1;

    while j <= Length(Source[i]) do
    begin
      C := Source[i][j];
      CurrentPos := j;
      Inc(j);

      case State of
        stStart:
          begin
            if IsRomanDigit(C) then // ПРИОРИТЕТ 1: Если это римская цифра, начинаем как римское число
            begin
              State := stRomanNum;
              CurrentLexeme := C;
            end
            else if IsIdentifierStart(C) then // ПРИОРИТЕТ 2: Если это другой символ идентификатора
            begin
              State := stIdentifier;
              CurrentLexeme := C;
            end
            else
            case C of
              ':':
                begin
                  State := stColon;
                  CurrentLexeme := C;
                end;
              '<': AddLexeme(lexLess, '<');
              '>': AddLexeme(lexGreater, '>');
              '=': AddLexeme(lexEqual, '=');
              ';': AddLexeme(lexSemicolon, ';');
              '{':
                begin
                  State := stComment;
                  CurrentLexeme := C;
                end;
              ' ', #9, #10, #13: ; // Пропуск пробелов
            else
              if (C >= #32) and (C <> #127) then
              begin
                Result := False;
                ErrorMessage := Format('Неизвестный символ "%s" (стр %d, поз %d)', [C, CurrentLine, CurrentPos]);
                Exit;
              end;
            end;
          end;

        stIdentifier:
          begin
            if IsIdentifierChar(C) then
              CurrentLexeme := CurrentLexeme + C
            else
            begin
              ProcessCurrentLexeme;
              Dec(j); // Переобработать текущий символ
            end;
          end;

        stRomanNum:
          begin
            if IsRomanDigit(C) then
              CurrentLexeme := CurrentLexeme + C
            else if IsIdentifierChar(C) then
            begin
              // Если после римских цифр идет другая буква/цифра (например, IXA), переключаемся в идентификатор
              State := stIdentifier;
              CurrentLexeme := CurrentLexeme + C;
            end
            else
            begin
              ProcessCurrentLexeme;
              Dec(j);
            end;
          end;

        stColon:
          begin
            if C = '=' then
            begin
              CurrentLexeme := ':=';
              ProcessCurrentLexeme;
            end
            else
            begin
              Result := False;
              ErrorMessage := Format('Ожидается "=" после ":" (стр %d, поз %d)', [CurrentLine, CurrentPos]);
              Exit;
            end;
          end;

        stComment:
          begin
            if C = '}' then
            begin
              State := stStart;
              CurrentLexeme := '';
            end;
            // Игнорируем все внутри комментария
          end;
      end;
    end;

    // Обработка конца строки
    ProcessCurrentLexeme;
  end;

  // Добавляем конец файла
  //LexemeList.Add(TLexeme.Create(lexEOF, 'EOF', CurrentLine, 1));
end;

end.

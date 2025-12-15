unit LexType;

{$mode objfpc}{$H+}

interface

type
  TLexType = (
    lexNone,        // Не распознано
    lexEOF,         // Конец файла
    lexIf,          // if
    lexThen,        // then
    lexElse,        // else
    lexAssign,      // :=
    lexLess,        // <
    lexGreater,     // >
    lexEqual,       // =
    lexSemicolon,   // ;
    lexIdentifier,  // Идентификатор
    lexRomanNum,    // Римское число
    lexComment      // Комментарий { }
  );

function LexTypeToString(LexType: TLexType): string;

implementation

function LexTypeToString(LexType: TLexType): string;
begin
  case LexType of
    lexEOF: Result := 'Конец файла';
    lexIf: Result := 'Ключевое слово if';
    lexThen: Result := 'Ключевое слово then';
    lexElse: Result := 'Ключевое слово else';
    lexAssign: Result := 'Оператор присваивания :=';
    lexLess: Result := 'Знак <';
    lexGreater: Result := 'Знак >';
    lexEqual: Result := 'Знак =';
    lexSemicolon: Result := 'Разделитель ;';
    lexIdentifier: Result := 'Идентификатор';
    lexRomanNum: Result := 'Римское число';
    lexComment: Result := 'Комментарий';
    else Result := 'Неизвестный тип';
  end;
end;

end.

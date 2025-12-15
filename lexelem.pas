unit LexElem;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, LexType;

type
  TLexeme = class
  public
    LexType: TLexType;
    Value: string;
    Line: Integer;
    Position: Integer;

    constructor Create(ALexType: TLexType; AValue: string; ALine, APos: Integer);
  end;

implementation

{ TLexeme }

constructor TLexeme.Create(ALexType: TLexType; AValue: string; ALine, APos: Integer);
begin
  inherited Create;
  LexType := ALexType;
  Value := AValue;
  Line := ALine;
  Position := APos;
end;

end.

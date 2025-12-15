unit LexElem;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, LexType;

type
  TLexeme = class
  private
    FLexType: TLexType;
    FValue: string;
    FLine: Integer;
    FPosition: Integer;
  public
    constructor Create(ALexType: TLexType; AValue: string; ALine, APos: Integer);

    property LexType: TLexType read FLexType;
    property Value: string read FValue;
    property Line: Integer read FLine;
    property Position: Integer read FPosition;
  end;

  TLexemeList = class
  private
    FList: TList;
  public
    constructor Create;
    destructor Destroy; override;

    procedure Add(ALexeme: TLexeme);
    procedure Clear;
    function GetCount: Integer;
    function GetLexeme(Index: Integer): TLexeme;
  end;

implementation

{ TLexeme }

constructor TLexeme.Create(ALexType: TLexType; AValue: string; ALine, APos: Integer);
begin
  inherited Create;
  FLexType := ALexType;
  FValue := AValue;
  FLine := ALine;
  FPosition := APos;
end;

{ TLexemeList }

constructor TLexemeList.Create;
begin
  inherited Create;
  FList := TList.Create;
end;

destructor TLexemeList.Destroy;
begin
  Clear;
  FList.Free;
  inherited Destroy;
end;

procedure TLexemeList.Add(ALexeme: TLexeme);
begin
  FList.Add(ALexeme);
end;

procedure TLexemeList.Clear;
var
  i: Integer;
begin
  for i := 0 to FList.Count - 1 do
    TLexeme(FList[i]).Free;
  FList.Clear;
end;

function TLexemeList.GetCount: Integer;
begin
  Result := FList.Count;
end;

function TLexemeList.GetLexeme(Index: Integer): TLexeme;
begin
  if (Index >= 0) and (Index < FList.Count) then
    Result := TLexeme(FList[Index])
  else
    Result := nil;
end;

end.

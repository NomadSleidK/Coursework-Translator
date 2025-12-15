unit Triads;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

type
  TTriadType = (
    TRD_NONE,      // NOP
    TRD_ASSIGN,    // :=
    TRD_IF,        // Conditional Jump (if false jump to)
    TRD_JMP,       // Unconditional Jump
    TRD_LESS,      // <
    TRD_GREATER,   // >
    TRD_EQUAL,     // =
    TRD_C,         // Constant (Result of convolution)
    TRD_SAME       // Same (Result of optimization)
  );

  TOperandType = (OP_CONST, OP_VAR, OP_LINK);

  { TOperand }
  TOperand = class
  public
    OpType: TOperandType;
    ConstVal: Integer;
    VarName: string;
    TriadNum: Integer;

    constructor CreateConst(AValue: Integer);
    constructor CreateVar(AName: string);
    constructor CreateLink(ATriadNum: Integer);

    function MakeString: string;
    function IsEqual(Other: TOperand): Boolean;
    // Helper to clone an operand
    function Clone: TOperand;
  end;

  { TTriad }
  TTriad = class
  public
    TriadType: TTriadType;
    Operands: array[0..1] of TOperand;

    constructor Create(AType: TTriadType; AOp1, AOp2: TOperand);
    destructor Destroy; override;
    function MakeString: string;
  end;

  { TTriadList }
  TTriadList = class(TList)
  private
    function GetTriad(Index: Integer): TTriad;
    procedure SetTriad(Index: Integer; Value: TTriad);
  public
    property Triads[Index: Integer]: TTriad read GetTriad write SetTriad; default;

    procedure Add(Triad: TTriad);
    procedure Clear; override;
    // Deep copy from Source
    procedure Assign(Source: TTriadList);
  end;

implementation

{ TOperand }

constructor TOperand.CreateConst(AValue: Integer);
begin
  inherited Create;
  OpType := OP_CONST;
  ConstVal := AValue;
end;

constructor TOperand.CreateVar(AName: string);
begin
  inherited Create;
  OpType := OP_VAR;
  VarName := AName;
end;

constructor TOperand.CreateLink(ATriadNum: Integer);
begin
  inherited Create;
  OpType := OP_LINK;
  TriadNum := ATriadNum;
end;

function TOperand.Clone: TOperand;
begin
  case OpType of
    OP_CONST: Result := TOperand.CreateConst(ConstVal);
    OP_VAR:   Result := TOperand.CreateVar(VarName);
    OP_LINK:  Result := TOperand.CreateLink(TriadNum);
  else
    Result := nil;
  end;
end;

function TOperand.MakeString: string;
begin
  case OpType of
    OP_CONST: Result := IntToStr(ConstVal);
    OP_VAR:   Result := VarName;
    OP_LINK:  Result := Format('^%d', [TriadNum]);
  end;
end;

function TOperand.IsEqual(Other: TOperand): Boolean;
begin
  if not Assigned(Other) then Exit(False);
  if OpType <> Other.OpType then Exit(False);

  case OpType of
    OP_CONST: Result := ConstVal = Other.ConstVal;
    OP_VAR:   Result := VarName = Other.VarName;
    OP_LINK:  Result := TriadNum = Other.TriadNum;
  else
    Result := False;
  end;
end;

{ TTriad }

constructor TTriad.Create(AType: TTriadType; AOp1, AOp2: TOperand);
begin
  inherited Create;
  TriadType := AType;
  Operands[0] := AOp1;
  Operands[1] := AOp2;
end;

destructor TTriad.Destroy;
begin
  if Assigned(Operands[0]) then Operands[0].Free;
  if Assigned(Operands[1]) then Operands[1].Free;
  inherited Destroy;
end;

function TTriad.MakeString: string;
var
  S1, S2: string;
begin
  if Assigned(Operands[0]) then S1 := Operands[0].MakeString else S1 := '';
  if Assigned(Operands[1]) then S2 := Operands[1].MakeString else S2 := '';

  case TriadType of
    TRD_NONE:    Result := 'nop (0, 0)';
    TRD_ASSIGN:  Result := Format(':= (%s, %s)', [S1, S2]);
    TRD_IF:      Result := Format('if (%s, %s)', [S1, S2]);
    TRD_JMP:     Result := Format('jmp (%s, %s)', [S1, S2]);
    TRD_LESS:    Result := Format('< (%s, %s)', [S1, S2]);
    TRD_GREATER: Result := Format('> (%s, %s)', [S1, S2]);
    TRD_EQUAL:   Result := Format('= (%s, %s)', [S1, S2]);
    TRD_C:       Result := Format('C (%s, %s)', [S1, S2]);
    TRD_SAME:    Result := Format('same (%s, %s)', [S1, S2]);
  else
    Result := 'unknown';
  end;
end;

{ TTriadList }

function TTriadList.GetTriad(Index: Integer): TTriad;
begin
  Result := TTriad(Items[Index]);
end;

procedure TTriadList.SetTriad(Index: Integer; Value: TTriad);
begin
  if Items[Index] <> nil then TTriad(Items[Index]).Free;
  Items[Index] := Value;
end;

procedure TTriadList.Add(Triad: TTriad);
begin
  inherited Add(Triad);
end;

procedure TTriadList.Clear;
var
  i: Integer;
begin
  for i := 0 to Count - 1 do
    if Items[i] <> nil then TTriad(Items[i]).Free;
  inherited Clear;
end;

procedure TTriadList.Assign(Source: TTriadList);
var
  i: Integer;
  SrcTr: TTriad;
  NewOp1, NewOp2: TOperand;
begin
  Self.Clear;
  for i := 0 to Source.Count - 1 do
  begin
    SrcTr := Source.Triads[i];
    NewOp1 := nil;
    NewOp2 := nil;

    if Assigned(SrcTr.Operands[0]) then NewOp1 := SrcTr.Operands[0].Clone;
    if Assigned(SrcTr.Operands[1]) then NewOp2 := SrcTr.Operands[1].Clone;

    Self.Add(TTriad.Create(SrcTr.TriadType, NewOp1, NewOp2));
  end;
end;

end.

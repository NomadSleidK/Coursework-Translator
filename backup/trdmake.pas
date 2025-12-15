unit TrdMake;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyntAnalyzer, Triads, LexType, LexElem;

// Returns the generated list. If an error occurs, returns nil (simplified)
function MakeTriadList(SyntaxRoot: TSyntaxTreeNode; TriadList: TTriadList): Boolean;

implementation

{ Helper: Roman to Int Conversion }
function RomanToInt(const S: string): Integer;
var
  UpperS: string;
  i, curr, next, res: Integer;

  function Val(c: Char): Integer;
  begin
    case c of
      'I': Result := 1;
      'V': Result := 5;
      'X': Result := 10;
      'L': Result := 50;
      'C': Result := 100;
      'D': Result := 500;
      'M': Result := 1000;
      else Result := 0;
    end;
  end;

begin
  UpperS := UpperCase(S);
  res := 0;
  for i := 1 to Length(UpperS) do
  begin
    curr := Val(UpperS[i]);
    if i < Length(UpperS) then
    begin
      next := Val(UpperS[i+1]);
      if curr < next then
        res := res - curr
      else
        res := res + curr;
    end
    else
      res := res + curr;
  end;
  Result := res;
end;

{ Helper: Extract clean value from Node string }
function GetNodeValue(Node: TSyntaxTreeNode; out IsRoman: Boolean): string;
var
  P: Integer;
begin
  Result := Node.Value;
  IsRoman := Pos('Римское число', Result) > 0;

  P := Pos(':', Result);
  if P > 0 then
    Result := Trim(Copy(Result, P + 1, Length(Result)));
end;

{ Helper: Create Operand from Node }
function CreateOpFromNode(Node: TSyntaxTreeNode): TOperand;
var
  ValStr: string;
  IsRoman: Boolean;
begin
  ValStr := GetNodeValue(Node, IsRoman);
  if IsRoman then
    Result := TOperand.CreateConst(RomanToInt(ValStr))
  else
    Result := TOperand.CreateVar(ValStr);
end;

{ --- Processing Functions --- }

{ Process Expression / Condition }
function ProcessExpression(Node: TSyntaxTreeNode; TriadList: TTriadList): Integer;
var
  Op1, Op2: TOperand;
  OpNode: TSyntaxTreeNode;
  TrType: TTriadType;
  OperatorStr: string;
  Dummy: Boolean;
begin
  Result := -1;
  // Format: LeftOp - Operator - RightOp
  if Node.Children.Count < 3 then Exit;

  // 1. Determine Operator
  OpNode := TSyntaxTreeNode(Node.Children[1]);
  OperatorStr := GetNodeValue(OpNode, Dummy);

  if OperatorStr = '<' then TrType := TRD_LESS
  else if OperatorStr = '>' then TrType := TRD_GREATER
  else if OperatorStr = '=' then TrType := TRD_EQUAL
  else Exit; // Unknown operator

  // 2. Create Operands
  Op1 := CreateOpFromNode(TSyntaxTreeNode(Node.Children[0]));
  Op2 := CreateOpFromNode(TSyntaxTreeNode(Node.Children[2]));

  // 3. Add Triad
  TriadList.Add(TTriad.Create(TrType, Op1, Op2));
  Result := TriadList.Count - 1;
end;

{ Process Assignment }
function ProcessAssignment(Node: TSyntaxTreeNode; TriadList: TTriadList): Integer;
var
  TargetOp, SourceOp: TOperand;
begin
  // Format: Var - := - Value
  TargetOp := CreateOpFromNode(TSyntaxTreeNode(Node.Children[0]));
  SourceOp := CreateOpFromNode(TSyntaxTreeNode(Node.Children[2]));

  TriadList.Add(TTriad.Create(TRD_ASSIGN, TargetOp, SourceOp));
  Result := TriadList.Count - 1;
end;

function ProcessStatement(Node: TSyntaxTreeNode; TriadList: TTriadList): Integer; forward;

{ Process IF }
function ProcessIf(Node: TSyntaxTreeNode; TriadList: TTriadList): Integer;
var
  CondNode, ThenWrapper, ElseWrapper: TSyntaxTreeNode;
  CondTriadIdx, IfTriadIdx, JumpTriadIdx: Integer;
begin
  // Children: [0] Condition, [1] ThenBranch, [2] ElseBranch (Optional)
  CondNode := TSyntaxTreeNode(Node.Children[0]);
  ThenWrapper := TSyntaxTreeNode(Node.Children[1]);

  // 1. Generate Condition Triad
  CondTriadIdx := ProcessExpression(CondNode, TriadList);

  // 2. Generate IF (Conditional Jump).
  // IF (CondResult, JmpTarget). If CondResult is 0 (false), jump to JmpTarget.
  // We don't know JmpTarget yet, fill with -1.
  TriadList.Add(TTriad.Create(TRD_IF, TOperand.CreateLink(CondTriadIdx), TOperand.CreateConst(-1)));
  IfTriadIdx := TriadList.Count - 1;

  // 3. Process THEN block (Child 0 of ThenWrapper)
  if ThenWrapper.Children.Count > 0 then
    ProcessStatement(TSyntaxTreeNode(ThenWrapper.Children[0]), TriadList);

  // 4. Handle ELSE
  if Node.Children.Count > 2 then
  begin
    ElseWrapper := TSyntaxTreeNode(Node.Children[2]);

    // We need a JMP at end of THEN to skip ELSE
    TriadList.Add(TTriad.Create(TRD_JMP, TOperand.CreateConst(-1), TOperand.CreateConst(0)));
    JumpTriadIdx := TriadList.Count - 1;

    // Patch IF to jump to start of ELSE (Current Count)
    TriadList.Triads[IfTriadIdx].Operands[1].ConstVal := TriadList.Count;

    // Process ELSE block
    if ElseWrapper.Children.Count > 0 then
      ProcessStatement(TSyntaxTreeNode(ElseWrapper.Children[0]), TriadList);

    // Patch JMP to jump to end (Current Count)
    TriadList.Triads[JumpTriadIdx].Operands[0].ConstVal := TriadList.Count;
  end
  else
  begin
    // No ELSE. Patch IF to jump to end (Current Count)
    TriadList.Triads[IfTriadIdx].Operands[1].ConstVal := TriadList.Count;
  end;

  Result := TriadList.Count - 1;
end;

function ProcessStatement(Node: TSyntaxTreeNode; TriadList: TTriadList): Integer;
begin
  Result := -1;
  if not Assigned(Node) then Exit;

  if Node.Value = 'Присваивание' then
    Result := ProcessAssignment(Node, TriadList)
  else if Node.Value = 'Оператор IF' then
    Result := ProcessIf(Node, TriadList)
  else if (Node.Value = 'Ветка THEN') or (Node.Value = 'Ветка ELSE') then
  begin
    if Node.Children.Count > 0 then
      Result := ProcessStatement(TSyntaxTreeNode(Node.Children[0]), TriadList);
  end;
end;

function MakeTriadList(SyntaxRoot: TSyntaxTreeNode; TriadList: TTriadList): Boolean;
var
  i: Integer;
begin
  Result := True;
  if (SyntaxRoot = nil) or (TriadList = nil) then Exit;

  // Root is "Программа", children are statements
  for i := 0 to SyntaxRoot.Children.Count - 1 do
  begin
    ProcessStatement(TSyntaxTreeNode(SyntaxRoot.Children[i]), TriadList);
  end;

  // ВАЖНО: Добавляем финальную пустую триаду (NOP) как точку выхода из программы.
  // Теперь все прыжки "в конец" (на TriadList.Count) будут указывать корректно на эту триаду.
  TriadList.Add(TTriad.Create(TRD_NONE, nil, nil));
end;

end.

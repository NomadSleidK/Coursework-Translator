unit SyntAnalyzer;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, LexType, LexElem;

type
  { Узел синтаксического дерева }
  TSyntaxTreeNode = class
  public
    Value: string;
    Children: TList;
    Lexeme: TLexeme; // Ссылка на исходную лексему для ошибок
    constructor Create(const AValue: string; ALexeme: TLexeme = nil);
    destructor Destroy; override;
    procedure AddChild(Child: TSyntaxTreeNode);
  end;

  { Класс парсера }
  TSyntaxParser = class
  private
    FLexemes: TList;
    FCurrentIndex: Integer;
    FErrorMessage: string;
    FErrorLexeme: TLexeme;

    function GetCurrent: TLexeme;
    function Next: Boolean;
    function Match(ExpectedType: TLexType): Boolean;
    function Peek: TLexeme;

    procedure SetError(const Msg: string; Lexeme: TLexeme = nil);

    // Методы разбора грамматики
    function ParseCondition(out Node: TSyntaxTreeNode): Boolean;
    function ParseAssignment(out Node: TSyntaxTreeNode): Boolean;
    function ParseIf(out Node: TSyntaxTreeNode): Boolean;
    function ParseStatement(out Node: TSyntaxTreeNode): Boolean;

  public
    constructor Create(Lexemes: TList);
    function Parse(out Root: TSyntaxTreeNode): Boolean;
    property ErrorMessage: string read FErrorMessage;
    property ErrorLexeme: TLexeme read FErrorLexeme;
  end;

function PerformSyntacticAnalysis(LexemeList: TList; out RootNode: TSyntaxTreeNode; out ErrorMsg: string): Boolean;

implementation

{ TSyntaxTreeNode }

constructor TSyntaxTreeNode.Create(const AValue: string; ALexeme: TLexeme = nil);
begin
  inherited Create;
  Value := AValue;
  Lexeme := ALexeme;
  Children := TList.Create;
end;

destructor TSyntaxTreeNode.Destroy;
var
  i: Integer;
begin
  if Assigned(Children) then
  begin
    for i := 0 to Children.Count - 1 do
      TSyntaxTreeNode(Children[i]).Free;
    Children.Free;
  end;
  inherited Destroy;
end;

procedure TSyntaxTreeNode.AddChild(Child: TSyntaxTreeNode);
begin
  if Assigned(Child) then
    Children.Add(Child);
end;

{ TSyntaxParser }

constructor TSyntaxParser.Create(Lexemes: TList);
begin
  FLexemes := Lexemes;
  FCurrentIndex := 0;
  FErrorMessage := '';
  FErrorLexeme := nil;
end;

function TSyntaxParser.GetCurrent: TLexeme;
begin
  if FCurrentIndex < FLexemes.Count then
    Result := TLexeme(FLexemes[FCurrentIndex])
  else
    Result := nil;
end;

function TSyntaxParser.Peek: TLexeme;
begin
  if FCurrentIndex + 1 < FLexemes.Count then
    Result := TLexeme(FLexemes[FCurrentIndex + 1])
  else
    Result := nil;
end;

function TSyntaxParser.Next: Boolean;
begin
  Inc(FCurrentIndex);
  Result := FCurrentIndex < FLexemes.Count;
end;

function TSyntaxParser.Match(ExpectedType: TLexType): Boolean;
var
  L: TLexeme;
begin
  L := GetCurrent;
  if (L <> nil) and (L.LexType = ExpectedType) then
  begin
    Next;
    Result := True;
  end
  else
  begin
    Result := False;
    SetError(Format('Ожидается %s', [LexTypeToString(ExpectedType)]), L);
  end;
end;

procedure TSyntaxParser.SetError(const Msg: string; Lexeme: TLexeme = nil);
begin
  FErrorMessage := Msg;
  FErrorLexeme := Lexeme;
  if Lexeme <> nil then
    FErrorMessage := FErrorMessage + Format(' (строка %d, позиция %d, найдено "%s")',
      [Lexeme.Line, Lexeme.Position, Lexeme.Value]);
end;

// Разбор условия (операнд оператор операнд)
function TSyntaxParser.ParseCondition(out Node: TSyntaxTreeNode): Boolean;
var
  LeftOperand, OperatorLex, RightOperand: TLexeme;
begin
  Result := False;
  Node := nil;

  // Левый операнд
  LeftOperand := GetCurrent;
  if (LeftOperand = nil) or
     ((LeftOperand.LexType <> lexIdentifier) and (LeftOperand.LexType <> lexRomanNum)) then
  begin
    SetError('Ожидается идентификатор или римское число', LeftOperand);
    Exit;
  end;
  Next;

  // Оператор
  OperatorLex := GetCurrent;
  if (OperatorLex = nil) or
     not (OperatorLex.LexType in [lexLess, lexGreater, lexEqual]) then
  begin
    SetError('Ожидается оператор сравнения (<, >, =)', OperatorLex);
    Exit;
  end;
  Next;

  // Правый операнд
  RightOperand := GetCurrent;
  if (RightOperand = nil) or
     ((RightOperand.LexType <> lexIdentifier) and (RightOperand.LexType <> lexRomanNum)) then
  begin
    SetError('Ожидается идентификатор или римское число', RightOperand);
    Exit;
  end;
  Next;

  // Создаем узел условия
  Node := TSyntaxTreeNode.Create('Условие', OperatorLex);

  // Добавляем операнды
  if LeftOperand.LexType = lexRomanNum then
    Node.AddChild(TSyntaxTreeNode.Create('Римское число: ' + LeftOperand.Value, LeftOperand))
  else
    Node.AddChild(TSyntaxTreeNode.Create('Идентификатор: ' + LeftOperand.Value, LeftOperand));

  Node.AddChild(TSyntaxTreeNode.Create('Оператор: ' + OperatorLex.Value, OperatorLex));

  if RightOperand.LexType = lexRomanNum then
    Node.AddChild(TSyntaxTreeNode.Create('Римское число: ' + RightOperand.Value, RightOperand))
  else
    Node.AddChild(TSyntaxTreeNode.Create('Идентификатор: ' + RightOperand.Value, RightOperand));

  Result := True;
end;

// Разбор присваивания
function TSyntaxParser.ParseAssignment(out Node: TSyntaxTreeNode): Boolean;
var
  LeftOperand, AssignOp, RightOperand: TLexeme;
begin
  Result := False;
  Node := nil;

  // Левая часть (переменная)
  LeftOperand := GetCurrent;
  if (LeftOperand = nil) or
     ((LeftOperand.LexType <> lexIdentifier) and (LeftOperand.LexType <> lexRomanNum)) then
  begin
    SetError('Ожидается идентификатор в левой части присваивания', LeftOperand);
    Exit;
  end;
  Next;

  // Оператор присваивания
  AssignOp := GetCurrent; // Запоминаем лексему присваивания
  if not Match(lexAssign) then
    Exit;

  // Правая часть (значение)
  RightOperand := GetCurrent;
  if (RightOperand = nil) or
     ((RightOperand.LexType <> lexIdentifier) and (RightOperand.LexType <> lexRomanNum)) then
  begin
    SetError('Ожидается идентификатор или римское число в правой части присваивания', RightOperand);
    Exit;
  end;
  Next;

  // Создаем узел присваивания
  Node := TSyntaxTreeNode.Create('Присваивание', AssignOp);

  // Добавляем операнды
  if LeftOperand.LexType = lexRomanNum then
    Node.AddChild(TSyntaxTreeNode.Create('Римское число: ' + LeftOperand.Value, LeftOperand))
  else
    Node.AddChild(TSyntaxTreeNode.Create('Идентификатор: ' + LeftOperand.Value, LeftOperand));

  Node.AddChild(TSyntaxTreeNode.Create('Оператор :=', AssignOp));

  if RightOperand.LexType = lexRomanNum then
    Node.AddChild(TSyntaxTreeNode.Create('Римское число: ' + RightOperand.Value, RightOperand))
  else
    Node.AddChild(TSyntaxTreeNode.Create('Идентификатор: ' + RightOperand.Value, RightOperand));

  Result := True;
end;

// Разбор оператора IF
function TSyntaxParser.ParseIf(out Node: TSyntaxTreeNode): Boolean;
var
  IfLexeme: TLexeme;
  ConditionNode, ThenNode, ElseNode: TSyntaxTreeNode;
  ThenBranchNode, ElseBranchNode: TSyntaxTreeNode;
begin
  Result := False;
  Node := nil;

  // Запоминаем лексему IF
  IfLexeme := GetCurrent;

  // Пропускаем 'if'
  if not Match(lexIf) then
    Exit;

  // Создаем узел IF
  Node := TSyntaxTreeNode.Create('Оператор IF', IfLexeme);

  // Условие
  if not ParseCondition(ConditionNode) then
  begin
    Node.Free;
    Node := nil;
    Exit;
  end;
  Node.AddChild(ConditionNode);

  // THEN
  if not Match(lexThen) then
  begin
    Node.Free;
    Node := nil;
    Exit;
  end;

  // Ветка THEN
  if not ParseStatement(ThenNode) then
  begin
    Node.Free;
    Node := nil;
    Exit;
  end;

  if ThenNode <> nil then
  begin
    ThenBranchNode := TSyntaxTreeNode.Create('Ветка THEN', nil);
    ThenBranchNode.AddChild(ThenNode);
    Node.AddChild(ThenBranchNode);
  end;

  // ELSE (опционально)
  if (GetCurrent <> nil) and (GetCurrent.LexType = lexElse) then
  begin
    Next; // Пропускаем ELSE

    if not ParseStatement(ElseNode) then
    begin
      Node.Free;
      Node := nil;
      Exit;
    end;

    if ElseNode <> nil then
    begin
      ElseBranchNode := TSyntaxTreeNode.Create('Ветка ELSE', nil);
      ElseBranchNode.AddChild(ElseNode);
      Node.AddChild(ElseBranchNode);
    end;
  end;

  Result := True;
end;

// Разбор оператора (IF или присваивание)
function TSyntaxParser.ParseStatement(out Node: TSyntaxTreeNode): Boolean;
var
  L: TLexeme;
begin
  Result := False;
  Node := nil;
  L := GetCurrent;

  if (L = nil) or (L.LexType = lexEOF) then
    Exit;

  case L.LexType of
    lexIf:
      Result := ParseIf(Node);
    lexIdentifier, lexRomanNum:
      begin
        // Проверяем, это присваивание или условие?
        // Если после идентификатора идет :=, то это присваивание
        if (Peek <> nil) and (Peek.LexType = lexAssign) then
          Result := ParseAssignment(Node)
        else
        begin
          SetError('Ожидается оператор присваивания или условие', L);
          Exit;
        end;
      end;
  else
    SetError('Ожидается начало оператора (if или идентификатор)', L);
    Exit;
  end;
end;

// Главный метод разбора
function TSyntaxParser.Parse(out Root: TSyntaxTreeNode): Boolean;
var
  StmtNode: TSyntaxTreeNode;
  L: TLexeme;
begin
  Result := True;
  Root := TSyntaxTreeNode.Create('Программа');

  while (GetCurrent <> nil) and (GetCurrent.LexType <> lexEOF) do
  begin
    L := GetCurrent;

    // Пропускаем точки с запятой между операторами
    if L.LexType = lexSemicolon then
    begin
      Next;
      Continue;
    end;

    // Разбираем оператор
    if not ParseStatement(StmtNode) then
    begin
      Result := False;
      Root.Free;
      Root := nil;
      Exit;
    end;

    if StmtNode <> nil then
      Root.AddChild(StmtNode);

    // Проверяем разделитель после оператора
    L := GetCurrent;
    if (L <> nil) and (L.LexType <> lexEOF) then
    begin
      if L.LexType = lexSemicolon then
      begin
        Next;
      end
      else if L.LexType = lexElse then
      begin
        SetError('Некорректное использование ELSE', L);
        Result := False;
        Root.Free;
        Root := nil;
        Exit;
      end
      else
      begin
        // Если следующий оператор начинается без разделителя
        SetError('Ожидается разделитель ";"', L);
        Result := False;
        Root.Free;
        Root := nil;
        Exit;
      end;
    end;
  end;

  // Проверяем, что дошли до конца файла
  if (GetCurrent = nil) or (GetCurrent.LexType <> lexEOF) then
  begin
    SetError('Ожидается конец файла', GetCurrent);
    Result := False;
    Root.Free;
    Root := nil;
  end;
end;

function PerformSyntacticAnalysis(LexemeList: TList; out RootNode: TSyntaxTreeNode; out ErrorMsg: string): Boolean;
var
  Parser: TSyntaxParser;
begin
  Parser := TSyntaxParser.Create(LexemeList);
  try
    Result := Parser.Parse(RootNode);
    if not Result then
      ErrorMsg := Parser.ErrorMessage;
  finally
    Parser.Free;
  end;
end;

end.

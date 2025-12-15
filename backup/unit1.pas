unit Unit1;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, Grids,
  ComCtrls, LexType, LexElem, LexAuto, SyntAnalyzer, Triads, TrdMake, TrdOpt;

type
  { TForm1 }
  TForm1 = class(TForm)
    ButtonLoad: TButton;
    ButtonAnalyze: TButton;
    EditFileName: TEdit;
    Label1: TLabel;
    Label2: TLabel;
    Label3: TLabel;
    Label4: TLabel;
    MemoSource: TMemo;
    MemoTriadsOriginal: TMemo;
    MemoTriadsAfterConst: TMemo;
    MemoTriadsAfterSame: TMemo;
    PageControl1: TPageControl;
    StringGridLexemes: TStringGrid;
    TabSheet1: TTabSheet;
    TabSheet2: TTabSheet;
    TabSheet3: TTabSheet;
    TabSheet4: TTabSheet;
    TreeViewSyntax: TTreeView;
    procedure ButtonAnalyzeClick(Sender: TObject);
    procedure ButtonLoadClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
  private
    LexemeList: TList;
    SyntaxTreeRoot: TSyntaxTreeNode;

    TriadListOriginal: TTriadList;
    TriadListFolded: TTriadList;
    TriadListOptimized: TTriadList;
    TriadListFinal: TTriadList; // <-- Новый список для 4-й колонки

    // Элементы UI для 4-й колонки, создаем динамически
    Label5: TLabel;
    MemoTriadsFinal: TMemo;

    procedure DisplayLexemes;
    procedure ClearLexemeList;
    procedure InitializeGrid;
    procedure InitializeLayout;
    procedure DisplaySyntaxTree;
    procedure ClearSyntaxTree;
    procedure DisplayTriads;
    procedure ClearTriadLists;
  public

  end;

var
  Form1: TForm1;

implementation

{$R *.lfm}

{ TForm1 }

procedure TForm1.InitializeLayout;
var
  ColWidth: Integer;
begin
  // Рассчитываем ширину для 4 колонок
  if TabSheet4.ClientWidth > 0 then
    ColWidth := (TabSheet4.ClientWidth - 40) div 4
  else
    ColWidth := 300; // Fallback

  // Настройка 1-й колонки (Исходные)
  if Assigned(MemoTriadsOriginal) then
  begin
    MemoTriadsOriginal.Align := alNone;
    MemoTriadsOriginal.Top := 58;
    MemoTriadsOriginal.Left := 10;
    MemoTriadsOriginal.Width := ColWidth;
    MemoTriadsOriginal.Height := TabSheet4.ClientHeight - 70;
    MemoTriadsOriginal.Anchors := [akTop, akLeft, akBottom];
    Label2.Left := 10;
  end;

  // Настройка 2-й колонки (Свертка)
  if Assigned(MemoTriadsAfterConst) then
  begin
    MemoTriadsAfterConst.Align := alNone;
    MemoTriadsAfterConst.Top := 58;
    MemoTriadsAfterConst.Left := 10 + ColWidth + 10;
    MemoTriadsAfterConst.Width := ColWidth;
    MemoTriadsAfterConst.Height := TabSheet4.ClientHeight - 70;
    MemoTriadsAfterConst.Anchors := [akTop, akLeft, akBottom];
    Label3.Left := MemoTriadsAfterConst.Left;
  end;

  // Настройка 3-й колонки (Лишние операции)
  if Assigned(MemoTriadsAfterSame) then
  begin
    MemoTriadsAfterSame.Align := alNone;
    MemoTriadsAfterSame.Top := 58;
    MemoTriadsAfterSame.Left := 10 + (ColWidth + 10) * 2;
    MemoTriadsAfterSame.Width := ColWidth;
    MemoTriadsAfterSame.Height := TabSheet4.ClientHeight - 70;
    MemoTriadsAfterSame.Anchors := [akTop, akLeft, akBottom];
    Label4.Left := MemoTriadsAfterSame.Left;
  end;

  // Настройка 4-й колонки (Финал)
  if Assigned(MemoTriadsFinal) then
  begin
    MemoTriadsFinal.Top := 58;
    MemoTriadsFinal.Left := 10 + (ColWidth + 10) * 3;
    MemoTriadsFinal.Width := ColWidth;
    MemoTriadsFinal.Height := TabSheet4.ClientHeight - 70;
    MemoTriadsFinal.Anchors := [akTop, akLeft, akBottom, akRight];
    Label5.Left := MemoTriadsFinal.Left;
  end;
end;

procedure TForm1.FormCreate(Sender: TObject);
begin
  LexemeList := TList.Create;
  SyntaxTreeRoot := nil;

  TriadListOriginal := TTriadList.Create;
  TriadListFolded := TTriadList.Create;
  TriadListOptimized := TTriadList.Create;
  TriadListFinal := TTriadList.Create; // <-- Создаем список

  InitializeGrid;

  // Создаем UI элементы для 4-й колонки динамически
  Label5 := TLabel.Create(Self);
  Label5.Parent := TabSheet4;
  Label5.Top := 16;
  Label5.Caption := 'Финал (чистый код):';
  Label5.AutoSize := True;

  MemoTriadsFinal := TMemo.Create(Self);
  MemoTriadsFinal.Parent := TabSheet4;
  MemoTriadsFinal.ScrollBars := ssBoth;
  MemoTriadsFinal.WordWrap := False;

  // Вызываем Layout после создания элементов
  InitializeLayout;
end;

procedure TForm1.FormDestroy(Sender: TObject);
begin
  ClearLexemeList;
  ClearSyntaxTree;
  ClearTriadLists;

  LexemeList.Free;
  TriadListOriginal.Free;
  TriadListFolded.Free;
  TriadListOptimized.Free;
  TriadListFinal.Free; // <-- Освобождаем
end;

procedure TForm1.ClearLexemeList;
var i: Integer;
begin
  for i := 0 to LexemeList.Count - 1 do
    TLexeme(LexemeList[i]).Free;
  LexemeList.Clear;
end;

procedure TForm1.ClearSyntaxTree;
begin
  if Assigned(SyntaxTreeRoot) then
  begin
    SyntaxTreeRoot.Free;
    SyntaxTreeRoot := nil;
  end;
end;

procedure TForm1.ClearTriadLists;
begin
  TriadListOriginal.Clear;
  TriadListFolded.Clear;
  TriadListOptimized.Clear;
  TriadListFinal.Clear; // <-- Очищаем
end;

procedure TForm1.ButtonLoadClick(Sender: TObject);
begin
  if FileExists(EditFileName.Text) then
    MemoSource.Lines.LoadFromFile(EditFileName.Text);
end;

procedure TForm1.ButtonAnalyzeClick(Sender: TObject);
var
  Source: TStringList;
  LexMsg, SynMsg: string;
begin
  ClearLexemeList;
  ClearSyntaxTree;
  ClearTriadLists;
  TreeViewSyntax.Items.Clear;

  Source := TStringList.Create;
  try
    Source.Assign(MemoSource.Lines);

    if AnalyzeSource(Source, LexemeList, LexMsg) then
    begin
      DisplayLexemes;
      if PerformSyntacticAnalysis(LexemeList, SyntaxTreeRoot, SynMsg) then
      begin
        DisplaySyntaxTree;

        // 1. Исходные
        MakeTriadList(SyntaxTreeRoot, TriadListOriginal);

        // 2. Свертка (Constant Folding)
        TriadListFolded.Assign(TriadListOriginal);
        OptimizeConvolution(TriadListFolded);

        // 3. Оптимизация (Common Subexpression Elimination)
        TriadListOptimized.Assign(TriadListFolded);
        OptimizeSame(TriadListOptimized);

        // 4. Финальная очистка (Удаление SAME и пересчет ссылок)
        TriadListFinal.Assign(TriadListOptimized);
        OptimizeCleanup(TriadListFinal);

        DisplayTriads;
      end
      else
        ShowMessage('Syntax Error: ' + SynMsg);
    end
    else
      ShowMessage('Lexical Error: ' + LexMsg);

  finally
    Source.Free;
  end;
end;

procedure TForm1.DisplayLexemes;
var i: Integer; Lex: TLexeme;
begin
  StringGridLexemes.RowCount := LexemeList.Count + 1;
  for i := 0 to LexemeList.Count - 1 do
  begin
    Lex := TLexeme(LexemeList[i]);
    StringGridLexemes.Cells[0, i+1] := IntToStr(i+1);
    StringGridLexemes.Cells[1, i+1] := LexTypeToString(Lex.LexType);
    StringGridLexemes.Cells[2, i+1] := Lex.Value;
    StringGridLexemes.Cells[3, i+1] := IntToStr(Lex.Line) + ':' + IntToStr(Lex.Position);
  end;
end;

procedure TForm1.DisplaySyntaxTree;
  procedure AddNode(Parent: TTreeNode; Node: TSyntaxTreeNode);
  var Child: TTreeNode; i: Integer;
  begin
    Child := TreeViewSyntax.Items.AddChild(Parent, Node.Value);
    for i := 0 to Node.Children.Count - 1 do
      AddNode(Child, TSyntaxTreeNode(Node.Children[i]));
  end;
begin
  TreeViewSyntax.Items.BeginUpdate;
  try
    if SyntaxTreeRoot <> nil then
    begin
      AddNode(nil, SyntaxTreeRoot);
      TreeViewSyntax.FullExpand;
    end;
  finally
    TreeViewSyntax.Items.EndUpdate;
  end;
end;

procedure TForm1.DisplayTriads;
var i: Integer;
begin
  // 1. Исходные
  if Assigned(MemoTriadsOriginal) then
  begin
    MemoTriadsOriginal.Lines.Clear;
    for i := 0 to TriadListOriginal.Count - 1 do
      MemoTriadsOriginal.Lines.Add(Format('%d: %s', [i, TriadListOriginal.Triads[i].MakeString]));
  end;

  // 2. Свертка
  if Assigned(MemoTriadsAfterConst) then
  begin
    MemoTriadsAfterConst.Lines.Clear;
    for i := 0 to TriadListFolded.Count - 1 do
      MemoTriadsAfterConst.Lines.Add(Format('%d: %s', [i, TriadListFolded.Triads[i].MakeString]));
  end;

  // 3. Same
  if Assigned(MemoTriadsAfterSame) then
  begin
    MemoTriadsAfterSame.Lines.Clear;
    for i := 0 to TriadListOptimized.Count - 1 do
      MemoTriadsAfterSame.Lines.Add(Format('%d: %s', [i, TriadListOptimized.Triads[i].MakeString]));
  end;

  // 4. Финал
  if Assigned(MemoTriadsFinal) then
  begin
    MemoTriadsFinal.Lines.Clear;
    for i := 0 to TriadListFinal.Count - 1 do
      MemoTriadsFinal.Lines.Add(Format('%d: %s', [i, TriadListFinal.Triads[i].MakeString]));
  end;
end;

procedure TForm1.InitializeGrid;
begin
  if not Assigned(StringGridLexemes) then Exit;
  StringGridLexemes.ColCount := 4;
  StringGridLexemes.Cells[0, 0] := 'No';
  StringGridLexemes.Cells[1, 0] := 'Type';
  StringGridLexemes.Cells[2, 0] := 'Value';
  StringGridLexemes.Cells[3, 0] := 'Pos';
end;

end.

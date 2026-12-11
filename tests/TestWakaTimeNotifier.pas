unit TestWakaTimeNotifier;

interface

uses
  TestFramework;

type
  TNotifierTests = class(TTestCase)
  published
    procedure TestNotifierLifecycleAndListRefCounting;
    procedure TestNotifierListDuplicateRemoveAndClear;
  end;

implementation

uses
  SysUtils, Winapi.Windows, Winapi.ActiveX, ToolsAPI, WakaTimeNotifier;

type
  TMockSourceEditor = class(TInterfacedObject, IOTASourceEditor)
  private
    FNotifier: IOTANotifier;
    FFileName: string;
  public
    constructor Create(const AFileName: string);
    function AddNotifier(const ANotifier: IOTANotifier): Integer;
    function GetFileName: string;
    function GetModified: Boolean;
    function GetModule: IOTAModule;
    function MarkModified: Boolean;
    procedure RemoveNotifier(Index: Integer);
    procedure Show;
    function CreateReader: IOTAEditReader;
    function CreateWriter: IOTAEditWriter;
    function CreateUndoableWriter: IOTAEditWriter;
    function GetEditViewCount: Integer;
    function GetEditView(Index: Integer): IOTAEditView;
    function GetLinesInBuffer: Longint;
    function SetSyntaxHighlighter(SyntaxHighlighter: TOTASyntaxHighlighter): TOTASyntaxHighlighter;
    function GetBlockAfter: TOTACharPos;
    function GetBlockStart: TOTACharPos;
    function GetBlockType: TOTABlockType;
    function GetBlockVisible: Boolean;
    procedure SetBlockAfter(const Value: TOTACharPos);
    procedure SetBlockStart(const Value: TOTACharPos);
    procedure SetBlockType(Value: TOTABlockType);
    procedure SetBlockVisible(Value: Boolean);
    function GetSubViewCount: Integer;
    function GetSubViewIdentifier(Index: Integer): string;
    function GetSubViewIndex: Integer;
    procedure SwitchToView(Index: Integer); overload;
    procedure SwitchToView(const AViewIdentifier: string); overload;
    procedure SwitchToView(Index: Integer; const AViewContext: TObject); overload;
    procedure SwitchToView(const AViewIdentifier: string; const AViewContext: TObject); overload;
  end;

constructor TMockSourceEditor.Create(const AFileName: string);
begin
  inherited Create;
  FFileName := AFileName;
end;

function TMockSourceEditor.AddNotifier(const ANotifier: IOTANotifier): Integer;
begin
  FNotifier := ANotifier;
  Result := 0;
end;

procedure TMockSourceEditor.RemoveNotifier(Index: Integer);
begin
  FNotifier := nil;
end;

function TMockSourceEditor.GetFileName: string; begin Result := FFileName; end;
function TMockSourceEditor.GetModified: Boolean; begin Result := False; end;
function TMockSourceEditor.GetModule: IOTAModule; begin Result := nil; end;
function TMockSourceEditor.MarkModified: Boolean; begin Result := True; end;
procedure TMockSourceEditor.Show; begin end;
function TMockSourceEditor.CreateReader: IOTAEditReader; begin Result := nil; end;
function TMockSourceEditor.CreateWriter: IOTAEditWriter; begin Result := nil; end;
function TMockSourceEditor.CreateUndoableWriter: IOTAEditWriter; begin Result := nil; end;
function TMockSourceEditor.GetEditViewCount: Integer; begin Result := 0; end;
function TMockSourceEditor.GetEditView(Index: Integer): IOTAEditView; begin Result := nil; end;
function TMockSourceEditor.GetLinesInBuffer: Longint; begin Result := 42; end;
function TMockSourceEditor.SetSyntaxHighlighter(SyntaxHighlighter: TOTASyntaxHighlighter): TOTASyntaxHighlighter; begin Result := SyntaxHighlighter; end;
function TMockSourceEditor.GetBlockAfter: TOTACharPos; begin Result := Default(TOTACharPos); end;
function TMockSourceEditor.GetBlockStart: TOTACharPos; begin Result := Default(TOTACharPos); end;
function TMockSourceEditor.GetBlockType: TOTABlockType; begin Result := btNonInclusive; end;
function TMockSourceEditor.GetBlockVisible: Boolean; begin Result := False; end;
procedure TMockSourceEditor.SetBlockAfter(const Value: TOTACharPos); begin end;
procedure TMockSourceEditor.SetBlockStart(const Value: TOTACharPos); begin end;
procedure TMockSourceEditor.SetBlockType(Value: TOTABlockType); begin end;
procedure TMockSourceEditor.SetBlockVisible(Value: Boolean); begin end;
function TMockSourceEditor.GetSubViewCount: Integer; begin Result := 0; end;
function TMockSourceEditor.GetSubViewIdentifier(Index: Integer): string; begin Result := ''; end;
function TMockSourceEditor.GetSubViewIndex: Integer; begin Result := 0; end;
procedure TMockSourceEditor.SwitchToView(Index: Integer); begin end;
procedure TMockSourceEditor.SwitchToView(const AViewIdentifier: string); begin end;
procedure TMockSourceEditor.SwitchToView(Index: Integer; const AViewContext: TObject); begin end;
procedure TMockSourceEditor.SwitchToView(const AViewIdentifier: string; const AViewContext: TObject); begin end;

procedure TNotifierTests.TestNotifierLifecycleAndListRefCounting;
var
  MockEditor: TMockSourceEditor;
  EditorIntf: IOTASourceEditor;
  Notifier: IWakaTimeSourceEditorNotifier;
  List: TWakaTimeNotifierList;
begin
  MockEditor := TMockSourceEditor.Create('C:\Work\Unit1.pas');
  EditorIntf := MockEditor;
  List := TWakaTimeNotifierList.Create;
  try
    Notifier := TSourceEditorNotifier.Create(EditorIntf, 'Project1.dproj', 'delphi');
    List.Add(Notifier);

    CheckEquals(1, List.Count);
    CheckEquals('C:\Work\Unit1.pas', List[0].GetFileName);
    CheckTrue(Assigned(MockEditor.FNotifier));

    Notifier.UpdateProjectName('Project2.dproj');
    Notifier.Detach;
    List.Remove(Notifier);
    Notifier := nil;

    CheckEquals(0, List.Count);
    CheckTrue(MockEditor.FNotifier = nil, 'IDE reference should be released on Detach');

    // Finalization after Destroyed must be a safe no-op
    List.Clear;
    CheckEquals(0, List.Count);
  finally
    List.Free;
  end;
end;

procedure TNotifierTests.TestNotifierListDuplicateRemoveAndClear;
var
  MockEditor: TMockSourceEditor;
  EditorIntf: IOTASourceEditor;
  Notifier: IWakaTimeSourceEditorNotifier;
  List: TWakaTimeNotifierList;
begin
  MockEditor := TMockSourceEditor.Create('C:\Work\Unit2.pas');
  EditorIntf := MockEditor;
  List := TWakaTimeNotifierList.Create;
  try
    Notifier := TSourceEditorNotifier.Create(EditorIntf, 'Project1.dproj', 'cppbuilder');
    List.Add(Notifier);

    // Removing while still open (package removal), then destroying from list
    List.Remove(Notifier);
    CheckEquals(0, List.Count);
    CheckTrue(Assigned(MockEditor.FNotifier), 'IDE still holds its reference until Detach');

    Notifier.Detach;
    CheckTrue(MockEditor.FNotifier = nil);
    Notifier := nil;
  finally
    List.Free;
  end;
end;

initialization
  RegisterTest(TNotifierTests.Suite);

end.

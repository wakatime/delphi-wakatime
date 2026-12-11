unit WakaTimeNotifier;

interface

uses
  Classes, SysUtils, ToolsAPI, WakaTimeCommandBuilder;

type
  IWakaTimeSourceEditorNotifier = interface(IOTAEditorNotifier)
    ['{8F6C4A2E-9B1D-4E7A-A5C3-1D2E3F4A5B6C}']
    function GetFileName: string;
    function HasView(const View: IOTAEditView): Boolean;
    procedure Detach;
    procedure UpdateProjectName(const AProjectName: string);
    procedure SendHeartbeatForEditor(const SourceEditor: IOTASourceEditor;
      Activity: TWakaTimeActivity = waCoding);
  end;

  IWakaTimeFormNotifier = interface(IOTAFormNotifier)
    ['{6B3E8D1A-4C2F-4A9B-B8D7-2E3F4A5B6C7D}']
    procedure Detach;
  end;

  // Reference-counted list of notifiers compatible with all Delphi versions
  TWakaTimeNotifierList = class
  private
    FList: TList;
    function GetItem(Index: Integer): IWakaTimeSourceEditorNotifier;
  public
    constructor Create;
    destructor Destroy; override;
    function Count: Integer;
    procedure Add(const Item: IWakaTimeSourceEditorNotifier);
    procedure Remove(const Item: IWakaTimeSourceEditorNotifier);
    procedure AddInterface(const Item: IInterface);
    procedure RemoveInterface(const Item: IInterface);
    procedure Clear;
    property Items[Index: Integer]: IWakaTimeSourceEditorNotifier read GetItem; default;
  end;

  TSourceEditorNotifier = class(TNotifierObject, IOTANotifier,
    IOTAEditorNotifier, IWakaTimeSourceEditorNotifier)
  private
    FEditor: IOTASourceEditor;
    FIndex: Integer;
    FProjectName: string;
    FPersonality: string;
    FDestroyed: Boolean;

    procedure SendHeartbeat(FileName: string; TotalLines: Integer; IsWrite:
      Boolean; const View: IOTAEditView = nil; Activity: TWakaTimeActivity = waCoding);
    procedure GetCursorPosition(const View: IOTAEditView; out Row, Col: Integer);

    { IWakaTimeSourceEditorNotifier }
    function GetFileName: string;
    function HasView(const View: IOTAEditView): Boolean;
    procedure Detach;
    procedure UpdateProjectName(const AProjectName: string);
    procedure SendHeartbeatForEditor(const SourceEditor: IOTASourceEditor;
      Activity: TWakaTimeActivity = waCoding);

    { IOTANotifier }
    procedure AfterSave;
    procedure BeforeSave;
    procedure Destroyed;
    procedure Modified;

    { IOTAEditorNotifier }
    procedure ViewActivated(const View: IOTAEditView);
    procedure ViewNotification(const View: IOTAEditView; Operation: TOperation);
  public
    constructor Create(AEditor: IOTASourceEditor; const ProjectName,
      Personality: string);
    destructor Destroy; override;
  end;

  TWakaTimeFormNotifier = class(TNotifierObject, IOTANotifier,
    IOTAFormNotifier, IWakaTimeFormNotifier)
  private
    FFormEditor: IOTAFormEditor;
    FIndex: Integer;
    FProjectName: string;
    FPersonality: string;
    FDestroyed: Boolean;

    procedure SendDesignHeartbeat;

    { IWakaTimeFormNotifier }
    procedure Detach;

    { IOTANotifier }
    procedure AfterSave;
    procedure BeforeSave;
    procedure Destroyed;
    procedure Modified;

    { IOTAFormNotifier }
    procedure FormActivated;
    procedure FormSaving;
    procedure ComponentRenamed(ComponentHandle: TOTAHandle;
      const OldName, NewName: string);
  public
    constructor Create(AFormEditor: IOTAFormEditor; const ProjectName,
      Personality: string);
    destructor Destroy; override;
  end;

  TIDENotifier = class(TNotifierObject, IOTANotifier, IOTAIDENotifier)
  private
    { IOTAIDENotifier }
    procedure FileNotification(NotifyCode: TOTAFileNotification; const FileName:
      string; var Cancel: Boolean);
    procedure BeforeCompile(const Project: IOTAProject; var Cancel: Boolean);
      overload;
    procedure AfterCompile(Succeeded: Boolean); overload;
  end;

procedure Register;

implementation

uses
  Windows,
  WakaTimeHeartbeatSender,
  WakaTimeLogger,
  WakaTimeSettings,
  WakaTimeDebuggerNotifier;

var
  SourceEditorNotifiers: TWakaTimeNotifierList = nil;
  FormNotifiers: TWakaTimeNotifierList = nil;
  IDENotifierIndex: Integer = -1;
  WakaTimeHeartbeatSender: TWakaTimeHeartbeatSender;

{ TWakaTimeNotifierList }

constructor TWakaTimeNotifierList.Create;
begin
  inherited Create;
  FList := TList.Create;
end;

destructor TWakaTimeNotifierList.Destroy;
begin
  Clear;
  FList.Free;
  inherited Destroy;
end;

function TWakaTimeNotifierList.GetItem(Index: Integer): IWakaTimeSourceEditorNotifier;
begin
  Result := IWakaTimeSourceEditorNotifier(Pointer(FList[Index]));
end;

function TWakaTimeNotifierList.Count: Integer;
begin
  Result := FList.Count;
end;

procedure TWakaTimeNotifierList.Add(const Item: IWakaTimeSourceEditorNotifier);
begin
  AddInterface(Item);
end;

procedure TWakaTimeNotifierList.Remove(const Item: IWakaTimeSourceEditorNotifier);
begin
  RemoveInterface(Item);
end;

procedure TWakaTimeNotifierList.AddInterface(const Item: IInterface);
begin
  if Assigned(Item) then
  begin
    Item._AddRef;
    FList.Add(Pointer(Item));
  end;
end;

procedure TWakaTimeNotifierList.RemoveInterface(const Item: IInterface);
var
  I: Integer;
begin
  for I := 0 to FList.Count - 1 do
    if FList[I] = Pointer(Item) then
    begin
      FList.Delete(I);
      Item._Release;
      Exit;
    end;
end;

procedure TWakaTimeNotifierList.Clear;
var
  I: Integer;
  Notifier: IWakaTimeSourceEditorNotifier;
begin
  for I := FList.Count - 1 downto 0 do
  begin
    Notifier := GetItem(I);
    FList.Delete(I);
    Notifier := nil;
  end;
end;

procedure ClearSourceEditorNotifiers;
var
  I: Integer;
  Notifier: IWakaTimeSourceEditorNotifier;
  FormNotifier: IWakaTimeFormNotifier;
begin
  if Assigned(SourceEditorNotifiers) then
  begin
    for I := SourceEditorNotifiers.Count - 1 downto 0 do
    begin
      try
        Notifier := SourceEditorNotifiers[I];
        Notifier.Detach;
        SourceEditorNotifiers.Remove(Notifier);
        Notifier := nil;
      except
        // Ignore errors while shutting down the IDE
      end;
    end;
  end;

  if Assigned(FormNotifiers) then
  begin
    for I := FormNotifiers.Count - 1 downto 0 do
    begin
      try
        FormNotifier := FormNotifiers[I] as IWakaTimeFormNotifier;
        FormNotifier.Detach;
        FormNotifiers.RemoveInterface(FormNotifier);
        FormNotifier := nil;
      except
        // Ignore errors while shutting down the IDE
      end;
    end;
  end;
end;

function FindSourceEditorNotifier(const FileName: string): IWakaTimeSourceEditorNotifier;
var
  I: Integer;
  Notifier: IWakaTimeSourceEditorNotifier;
begin
  Result := nil;
  if not Assigned(SourceEditorNotifiers) then
    Exit;

  for I := 0 to SourceEditorNotifiers.Count - 1 do
  begin
    Notifier := SourceEditorNotifiers[I];
    if SameText(Notifier.GetFileName, FileName) then
    begin
      Result := Notifier;
      Exit;
    end;
  end;
end;

function GetProjectPersonality(const Project: IOTAProject; const FileName: string): string;
begin
  if IsCppBuilderFileOrPersonality(FileName, '') then
    Exit('cppbuilder');

  {$IF CompilerVersion >= 17.0}
  if Assigned(Project) then
  begin
    if IsCppBuilderFileOrPersonality('', Project.Personality) then
      Exit('cppbuilder');
  end;
  {$IFEND}

  Result := WakaSettings.IDEPersonality;
end;

procedure SendHeartbeatForSourceEditor(const SourceEditor: IOTASourceEditor;
  Activity: TWakaTimeActivity = waCoding);
var
  Notifier: IWakaTimeSourceEditorNotifier;
begin
  if not Assigned(SourceEditor) then
    Exit;

  Notifier := FindSourceEditorNotifier(SourceEditor.FileName);
  if Assigned(Notifier) then
    Notifier.SendHeartbeatForEditor(SourceEditor, Activity);
end;

procedure InstallSourceEditorNotifiers(Module: IOTAModule);
var
  I: Integer;
  SourceEditor: IOTASourceEditor;
  FormEditor: IOTAFormEditor;
  Notifier: IWakaTimeSourceEditorNotifier;
  FormNotifier: IWakaTimeFormNotifier;
  Project: IOTAProject;
  ProjectName, Personality, EditorFileName: string;
begin
  if not Assigned(Module) then
    Exit;

  TWakaTimeLogger.Log('InstallSourceEditorNotifiers called for: ' + Module.FileName);

  Project := GetActiveProject;

  if Project <> nil then
    ProjectName := ExtractFileName(Project.FileName)
  else
    ProjectName := '';

  TWakaTimeLogger.Log('ProjectName: ' + ProjectName);

  for I := 0 to Module.ModuleFileCount - 1 do
  begin
    if not Assigned(Module.ModuleFileEditors[I]) then
      Continue;

    EditorFileName := Module.ModuleFileEditors[I].FileName;
    TWakaTimeLogger.Log('Checking file: ' + EditorFileName);

    if Supports(Module.ModuleFileEditors[I], IOTASourceEditor, SourceEditor) then
    begin
      if not Assigned(FindSourceEditorNotifier(SourceEditor.FileName)) then
      begin
        try
          Personality := GetProjectPersonality(Project, SourceEditor.FileName);
          Notifier := TSourceEditorNotifier.Create(SourceEditor, ProjectName, Personality);
          SourceEditorNotifiers.Add(Notifier);
          TWakaTimeLogger.Log('Notifier created for: ' + SourceEditor.FileName);
          Notifier := nil;
        except
          on E: Exception do
            TWakaTimeLogger.Log('Exception when creating notifier for: ' + SourceEditor.FileName + '. Error: ' + E.Message);
        end;
      end;
      SourceEditor := nil;
    end
    else if Supports(Module.ModuleFileEditors[I], IOTAFormEditor, FormEditor) then
    begin
      try
        Personality := GetProjectPersonality(Project, EditorFileName);
        FormNotifier := TWakaTimeFormNotifier.Create(FormEditor, ProjectName, Personality);
        FormNotifiers.AddInterface(FormNotifier);
        TWakaTimeLogger.Log('Form notifier created for: ' + EditorFileName);
        FormNotifier := nil;
      except
        on E: Exception do
          TWakaTimeLogger.Log('Exception when creating form notifier for: ' + EditorFileName + '. Error: ' + E.Message);
      end;
      FormEditor := nil;
    end
    else
      TWakaTimeLogger.Log('File does not support IOTASourceEditor or IOTAFormEditor: ' + EditorFileName);
  end;
end;

procedure Register;
var
  Services: IOTAServices;
  ModuleServices: IOTAModuleServices;
  EditorServices: IOTAEditorServices;
  EditorTopView: IOTAEditView;
  Notifier: IWakaTimeSourceEditorNotifier;
  I: Integer;
begin
  SourceEditorNotifiers := TWakaTimeNotifierList.Create;
  FormNotifiers := TWakaTimeNotifierList.Create;
  WakaSettings.EnsureCLIInstalled;
  InstallDebuggerNotifier;

  // install IDE notifier so that we can install editor notifiers for any newly opened module
  Services := BorlandIDEServices as IOTAServices;
  IDENotifierIndex := Services.AddNotifier(TIDENotifier.Create);

  // install editor notifiers for all currently open modules
  ModuleServices := BorlandIDEServices as IOTAModuleServices;
  if ModuleServices.ModuleCount = 0 then
    Exit;
  for I := 0 to ModuleServices.ModuleCount - 1 do
    InstallSourceEditorNotifiers(ModuleServices.Modules[I]);

  // hook currently active module
  EditorServices := BorlandIDEServices as IOTAEditorServices;
  if not Assigned(EditorServices) then
    Exit;

  EditorTopView := EditorServices.TopView;
  if not Assigned(EditorTopView) then
    Exit;

  for I := 0 to SourceEditorNotifiers.Count - 1 do
  begin
    Notifier := SourceEditorNotifiers[I];
    if Notifier.HasView(EditorTopView) then
    begin
      Notifier.ViewActivated(EditorTopView);
      Break;
    end;
  end;
end;

procedure RemoveIDENotifier;
var
  Services: IOTAServices;
begin
  if IDENotifierIndex >= 0 then
  begin
    if Supports(BorlandIDEServices, IOTAServices, Services) then
      Services.RemoveNotifier(IDENotifierIndex);
    IDENotifierIndex := -1;
  end;
end;

procedure TSourceEditorNotifier.GetCursorPosition(const View: IOTAEditView; out Row, Col: Integer);
var
  TargetView: IOTAEditView;
  Pos: TOTAEditPos;
begin
  Row := 0;
  Col := 0;
  try
    TargetView := View;
    if not Assigned(TargetView) and Assigned(FEditor) and (FEditor.EditViewCount > 0) then
      TargetView := FEditor.EditViews[0];
    if Assigned(TargetView) then
    begin
      Pos := TargetView.GetCursorPos;
      Row := Pos.Line;
      Col := Pos.Col;
    end;
  except
    // Ignore cursor query errors when the view is closing
  end;
end;

procedure TSourceEditorNotifier.SendHeartbeat(FileName: string; TotalLines:
  Integer; IsWrite: Boolean; const View: IOTAEditView = nil; Activity: TWakaTimeActivity = waCoding);
var
  Row, Col: Integer;
begin
  if Assigned(WakaTimeHeartbeatSender) then
  begin
    GetCursorPosition(View, Row, Col);
    WakaTimeHeartbeatSender.SendHeartbeat(FileName, FProjectName, TotalLines, IsWrite, FPersonality, Activity, Row, Col);
  end;
end;

procedure TSourceEditorNotifier.Destroyed;
var
  Editor: IOTASourceEditor;
  Idx: Integer;
begin
  if FDestroyed then
    Exit;
  FDestroyed := True;

  Editor := FEditor;
  Idx := FIndex;
  FEditor := nil;
  FIndex := -1;

  // Remove from our list first, keeping the IDE reference alive until the end
  // of this method so Self is not destroyed while still executing.
  if Assigned(SourceEditorNotifiers) then
    SourceEditorNotifiers.Remove(Self);

  if Assigned(Editor) and (Idx >= 0) then
  begin
    try
      Editor.RemoveNotifier(Idx);
    except
      // The IDE ignores exceptions here, and the editor may already be closing.
    end;
  end;
end;

procedure TSourceEditorNotifier.Detach;
var
  Editor: IOTASourceEditor;
  Idx: Integer;
begin
  if FDestroyed then
    Exit;
  FDestroyed := True;

  Editor := FEditor;
  Idx := FIndex;
  FEditor := nil;
  FIndex := -1;

  if Assigned(Editor) and (Idx >= 0) then
  begin
    try
      Editor.RemoveNotifier(Idx);
    except
      // Ignore errors during package removal / IDE shutdown
    end;
  end;
end;

procedure TSourceEditorNotifier.Modified;
begin
  try
    // Typing is activity, not a file save; only AfterSave sends IsWrite=True
    if Assigned(FEditor) and not FDestroyed then
      SendHeartbeat(FEditor.FileName, FEditor.GetLinesInBuffer, False);
  except
    // eating
  end;
end;

procedure TSourceEditorNotifier.ViewActivated(const View: IOTAEditView);
begin
  try
    if Assigned(FEditor) and not FDestroyed then
      SendHeartbeat(FEditor.FileName, FEditor.GetLinesInBuffer, False, View);
  except
    // Ignore editor state changes during shutdown
  end;
end;

procedure TSourceEditorNotifier.ViewNotification(const View: IOTAEditView;
  Operation: TOperation);
begin
  if Operation <> opRemove then
    ViewActivated(View);
end;

procedure TSourceEditorNotifier.AfterSave;
begin
  try
    if Assigned(FEditor) and not FDestroyed then
      SendHeartbeat(FEditor.FileName, FEditor.GetLinesInBuffer, True);
  except
    // Ignore editor state changes during shutdown
  end;
end;

procedure TSourceEditorNotifier.BeforeSave;
begin
  // Intentionally empty: AfterSave sends the single IsWrite=True heartbeat
  inherited BeforeSave;
end;

constructor TSourceEditorNotifier.Create(AEditor: IOTASourceEditor; const
  ProjectName, Personality: string);
begin
  inherited Create;
  FEditor := AEditor;
  FProjectName := ProjectName;
  FPersonality := Personality;
  FIndex := FEditor.AddNotifier(Self);
end;

destructor TSourceEditorNotifier.Destroy;
begin
  if not FDestroyed then
    Detach;
  FEditor := nil;

  inherited Destroy;
end;

function TSourceEditorNotifier.GetFileName: string;
begin
  if Assigned(FEditor) then
    Result := FEditor.FileName
  else
    Result := '';
end;

function TSourceEditorNotifier.HasView(const View: IOTAEditView): Boolean;
var
  J: Integer;
begin
  Result := False;
  if not Assigned(FEditor) or not Assigned(View) or FDestroyed then
    Exit;

  for J := 0 to FEditor.EditViewCount - 1 do
    if FEditor.EditViews[J] = View then
    begin
      Result := True;
      Exit;
    end;
end;

procedure TSourceEditorNotifier.UpdateProjectName(const AProjectName: string);
begin
  FProjectName := AProjectName;
end;

procedure TSourceEditorNotifier.SendHeartbeatForEditor(const SourceEditor: IOTASourceEditor;
  Activity: TWakaTimeActivity = waCoding);
begin
  try
    if Assigned(SourceEditor) and not FDestroyed then
      SendHeartbeat(SourceEditor.FileName, SourceEditor.GetLinesInBuffer, False, nil, Activity);
  except
    // Ignore errors if the buffer is no longer available
  end;
end;

{ TWakaTimeFormNotifier }

constructor TWakaTimeFormNotifier.Create(AFormEditor: IOTAFormEditor; const
  ProjectName, Personality: string);
begin
  inherited Create;
  FFormEditor := AFormEditor;
  FProjectName := ProjectName;
  FPersonality := Personality;
  FIndex := FFormEditor.AddNotifier(Self);
end;

destructor TWakaTimeFormNotifier.Destroy;
begin
  if not FDestroyed then
    Detach;
  FFormEditor := nil;
  inherited Destroy;
end;

procedure TWakaTimeFormNotifier.SendDesignHeartbeat;
begin
  try
    if Assigned(FFormEditor) and not FDestroyed and Assigned(WakaTimeHeartbeatSender) then
      WakaTimeHeartbeatSender.SendHeartbeat(FFormEditor.FileName, FProjectName, 0, False,
        FPersonality, waDesigning);
  except
    // Ignore errors when form designer is closing
  end;
end;

procedure TWakaTimeFormNotifier.Detach;
var
  FormEditor: IOTAFormEditor;
  Idx: Integer;
begin
  if FDestroyed then
    Exit;
  FDestroyed := True;

  FormEditor := FFormEditor;
  Idx := FIndex;
  FFormEditor := nil;
  FIndex := -1;

  if Assigned(FormEditor) and (Idx >= 0) then
  begin
    try
      FormEditor.RemoveNotifier(Idx);
    except
      // Ignore errors during package removal / IDE shutdown
    end;
  end;
end;

procedure TWakaTimeFormNotifier.AfterSave;
begin
end;

procedure TWakaTimeFormNotifier.BeforeSave;
begin
end;

procedure TWakaTimeFormNotifier.Destroyed;
var
  FormEditor: IOTAFormEditor;
  Idx: Integer;
begin
  if FDestroyed then
    Exit;
  FDestroyed := True;

  FormEditor := FFormEditor;
  Idx := FIndex;
  FFormEditor := nil;
  FIndex := -1;

  if Assigned(FormNotifiers) then
    FormNotifiers.RemoveInterface(Self);

  if Assigned(FormEditor) and (Idx >= 0) then
  begin
    try
      FormEditor.RemoveNotifier(Idx);
    except
      // Ignore errors during shutdown
    end;
  end;
end;

procedure TWakaTimeFormNotifier.Modified;
begin
  SendDesignHeartbeat;
end;

procedure TWakaTimeFormNotifier.FormActivated;
begin
  SendDesignHeartbeat;
end;

procedure TWakaTimeFormNotifier.FormSaving;
begin
  SendDesignHeartbeat;
end;

procedure TWakaTimeFormNotifier.ComponentRenamed(ComponentHandle: TOTAHandle;
  const OldName, NewName: string);
begin
  SendDesignHeartbeat;
end;

procedure TIDENotifier.AfterCompile(Succeeded: Boolean);
var
  EditorServices: IOTAEditorServices;
  EditBuffer: IOTAEditBuffer;
  SourceEditor: IOTASourceEditor;
begin
  try
    if not Supports(BorlandIDEServices, IOTAEditorServices, EditorServices) then
      Exit;

    EditBuffer := EditorServices.TopBuffer;
    if Assigned(EditBuffer) and Supports(EditBuffer, IOTASourceEditor, SourceEditor) then
      SendHeartbeatForSourceEditor(SourceEditor, waBuilding);
  except
    // Ignore errors during IDE shutdown
  end;
end;

procedure TIDENotifier.BeforeCompile(const Project: IOTAProject; var Cancel:
  Boolean);
var
  SourceEditor: IOTASourceEditor;
begin
  try
    if Assigned(Project) and Supports(Project.CurrentEditor, IOTASourceEditor, SourceEditor) then
      SendHeartbeatForSourceEditor(SourceEditor, waBuilding);
  except
    // Ignore errors during compilation
  end;
end;

procedure TIDENotifier.FileNotification(NotifyCode: TOTAFileNotification; const FileName: string; var Cancel: Boolean);
var
  ModuleServices: IOTAModuleServices;
  Module: IOTAModule;
  EditorServices: IOTAEditorServices;
  EditBuffer: IOTAEditBuffer;
  SourceEditor: IOTASourceEditor;
  Project: IOTAProject;
  ProjectName: string;
  Notifier: IWakaTimeSourceEditorNotifier;
  I: Integer;
begin
  try
    TWakaTimeLogger.Log('FileNotification called for: ' + FileName);

    // Ignore .bpg files
    if SameText(ExtractFileExt(FileName), '.bpg') then
    begin
      TWakaTimeLogger.Log('Ignoring .bpg file: ' + FileName);
      Exit;
    end;

    // Keep cached project names in sync when the active project or group changes
    if NotifyCode in [ofnActiveProjectChanged, ofnEndProjectGroupOpen, ofnEndProjectGroupClose] then
    begin
      if Assigned(SourceEditorNotifiers) then
      begin
        Project := GetActiveProject;
        if Assigned(Project) then
          ProjectName := ExtractFileName(Project.FileName)
        else
          ProjectName := '';
        for I := 0 to SourceEditorNotifiers.Count - 1 do
        begin
          Notifier := SourceEditorNotifiers[I];
          Notifier.UpdateProjectName(ProjectName);
        end;
      end;
      Exit;
    end;

    ModuleServices := BorlandIDEServices as IOTAModuleServices;
    Module := ModuleServices.FindModule(FileName);

    if Assigned(Module) then
    begin
      TWakaTimeLogger.Log('Module found for: ' + FileName);

      case NotifyCode of
        ofnFileOpened:
          begin
            TWakaTimeLogger.Log('File opened: ' + FileName);
            InstallSourceEditorNotifiers(Module);
          end;
        ofnFileClosing:
          begin
            TWakaTimeLogger.Log('File closing: ' + FileName);
            if Supports(BorlandIDEServices, IOTAEditorServices, EditorServices) then
            begin
              EditBuffer := EditorServices.TopBuffer;
              if Assigned(EditBuffer) and Supports(EditBuffer, IOTASourceEditor, SourceEditor) then
                SendHeartbeatForSourceEditor(SourceEditor);
            end;
          end;
      end;
    end
    else
      TWakaTimeLogger.Log('No module found for: ' + FileName);
  except
    on E: Exception do
      TWakaTimeLogger.Log('Exception in FileNotification: ' + E.Message);
  end;
end;

initialization
  WakaTimeHeartbeatSender := TWakaTimeHeartbeatSender.Create;

finalization
  UninstallDebuggerNotifier;
  RemoveIDENotifier;
  ClearSourceEditorNotifiers;
  FreeAndNil(FormNotifiers);
  FreeAndNil(SourceEditorNotifiers);
  FreeAndNil(WakaTimeHeartbeatSender);

end.

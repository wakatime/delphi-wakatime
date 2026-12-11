unit WakaTimeDebuggerNotifier;

interface

uses
  SysUtils, ToolsAPI;

type
  TWakaTimeDebuggerNotifier = class(TNotifierObject, IOTADebuggerNotifier
    {$IF CompilerVersion >= 20.0}, IOTADebuggerNotifier90{$IFEND})
  private
    { IOTANotifier }
    procedure AfterSave;
    procedure BeforeSave;
    procedure Destroyed;
    procedure Modified;

    { IOTADebuggerNotifier }
    procedure ProcessCreated(const Process: IOTAProcess);
    procedure ProcessDestroyed(const Process: IOTAProcess);
    procedure BreakpointAdded(const Breakpoint: IOTABreakpoint);
    procedure BreakpointDeleted(const Breakpoint: IOTABreakpoint);

    {$IF CompilerVersion >= 20.0}
    { IOTADebuggerNotifier90 }
    procedure BreakpointChanged(const Breakpoint: IOTABreakpoint);
    procedure CurrentProcessChanged(const Process: IOTAProcess);
    procedure ProcessStateChanged(const Process: IOTAProcess);
    function BeforeProgramLaunch(const Project: IOTAProject): Boolean;
    procedure ProcessMemoryChanged;
    {$ENDIF}
  end;

function InstallDebuggerNotifier: Boolean;
procedure UninstallDebuggerNotifier;

implementation

uses
  WakaTimeHeartbeatSender,
  WakaTimeLogger,
  WakaTimeSettings,
  WakaTimeCommandBuilder;

var
  DebuggerNotifierIndex: Integer = -1;
  DebuggerNotifierObj: TWakaTimeDebuggerNotifier;
  WakaTimeHeartbeatSender: TWakaTimeHeartbeatSender;

procedure ReportDebugActivity(const Process: IOTAProcess);
var
  EditorServices: IOTAEditorServices;
  EditBuffer: IOTAEditBuffer;
  SourceEditor: IOTASourceEditor;
  Project: IOTAProject;
  FileName, ProjectName: string;
  TotalLines: Integer;
begin
  try
    if not Assigned(Process) then
      Exit;

    if not (Process.ProcessState in [psRunning, psStopped, psException]) then
      Exit;

    FileName := Process.ExeName;
    TotalLines := 0;

    if Supports(BorlandIDEServices, IOTAEditorServices, EditorServices) then
    begin
      EditBuffer := EditorServices.TopBuffer;
      if Assigned(EditBuffer) and Supports(EditBuffer, IOTASourceEditor, SourceEditor) then
      begin
        FileName := SourceEditor.FileName;
        TotalLines := SourceEditor.GetLinesInBuffer;
      end;
    end;

    Project := GetActiveProject;
    if Assigned(Project) then
      ProjectName := ExtractFileName(Project.FileName)
    else
      ProjectName := '';

    WakaTimeHeartbeatSender.SendHeartbeat(FileName, ProjectName, TotalLines, False,
      WakaSettings.IDEPersonality, waDebugging);
  except
    on E: Exception do
      TWakaTimeLogger.Log('Error reporting debug activity: ' + E.Message);
  end;
end;

function InstallDebuggerNotifier: Boolean;
var
  DebuggerServices: IOTADebuggerServices60;
begin
  Result := False;
  if DebuggerNotifierIndex >= 0 then
  begin
    Result := True;
    Exit;
  end;

  if Supports(BorlandIDEServices, IOTADebuggerServices60, DebuggerServices) then
  begin
    DebuggerNotifierObj := TWakaTimeDebuggerNotifier.Create;
    DebuggerNotifierIndex := DebuggerServices.AddNotifier(DebuggerNotifierObj);
    Result := DebuggerNotifierIndex >= 0;
  end;
end;

procedure UninstallDebuggerNotifier;
var
  DebuggerServices: IOTADebuggerServices60;
begin
  if DebuggerNotifierIndex >= 0 then
  begin
    if Supports(BorlandIDEServices, IOTADebuggerServices60, DebuggerServices) then
      DebuggerServices.RemoveNotifier(DebuggerNotifierIndex);
    DebuggerNotifierIndex := -1;
    DebuggerNotifierObj := nil;
  end;
end;

procedure TWakaTimeDebuggerNotifier.AfterSave;
begin
end;

procedure TWakaTimeDebuggerNotifier.BeforeSave;
begin
end;

procedure TWakaTimeDebuggerNotifier.Destroyed;
begin
end;

procedure TWakaTimeDebuggerNotifier.Modified;
begin
end;

procedure TWakaTimeDebuggerNotifier.ProcessCreated(const Process: IOTAProcess);
begin
  ReportDebugActivity(Process);
end;

procedure TWakaTimeDebuggerNotifier.ProcessDestroyed(const Process: IOTAProcess);
begin
end;

procedure TWakaTimeDebuggerNotifier.BreakpointAdded(const Breakpoint: IOTABreakpoint);
begin
end;

procedure TWakaTimeDebuggerNotifier.BreakpointDeleted(const Breakpoint: IOTABreakpoint);
begin
end;

{$IF CompilerVersion >= 20.0}
procedure TWakaTimeDebuggerNotifier.BreakpointChanged(const Breakpoint: IOTABreakpoint);
begin
end;

procedure TWakaTimeDebuggerNotifier.CurrentProcessChanged(const Process: IOTAProcess);
begin
end;

procedure TWakaTimeDebuggerNotifier.ProcessStateChanged(const Process: IOTAProcess);
begin
  ReportDebugActivity(Process);
end;

function TWakaTimeDebuggerNotifier.BeforeProgramLaunch(const Project: IOTAProject): Boolean;
begin
  Result := True;
end;

procedure TWakaTimeDebuggerNotifier.ProcessMemoryChanged;
begin
end;
{$IFEND}

initialization
  WakaTimeHeartbeatSender := TWakaTimeHeartbeatSender.Create;

finalization
  UninstallDebuggerNotifier;
  FreeAndNil(WakaTimeHeartbeatSender);

end.

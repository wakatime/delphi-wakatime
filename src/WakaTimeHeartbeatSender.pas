unit WakaTimeHeartbeatSender;

interface

uses
  SysUtils, DateUtils, WakaTimeSendHeartbeatThread, WakaTimeLogger, WakaTimeCommandBuilder;

const
  HeartbeatIntervalMinutes = 2; // default interval before sending non-write heartbeats

type
  TWakaTimeHeartbeatSender = class
  private
    FLastSentFile: string;
    FLastSentCategory: string;
    FLastSentTime: TDateTime;
    function EnoughTimeHasPassed: Boolean;
    function CurrentlyFocusedFileHasChanged(const FileName: string): Boolean;
    function CategoryHasChanged(const Category: string): Boolean;
  public
    procedure SendHeartbeat(const FileName: string; ProjectName: string; TotalLines: Integer;
      IsFileSavedEvent: Boolean; const Personality: string = '';
      Activity: TWakaTimeActivity = waCoding; LineNo: Integer = 0; CursorPos: Integer = 0);
  end;

function ShouldSendHeartbeat(const LastTime, CurrentTime: TDateTime;
  const LastFile, LastCategory, CurrentFile, CurrentCategory: string;
  IsWrite: Boolean): Boolean;

implementation

uses WakaTimeSettings;

function ShouldSendHeartbeat(const LastTime, CurrentTime: TDateTime;
  const LastFile, LastCategory, CurrentFile, CurrentCategory: string;
  IsWrite: Boolean): Boolean;
begin
  Result := IsWrite
    or (CurrentFile <> LastFile)
    or (CurrentCategory <> LastCategory)
    or ((CurrentTime - LastTime) > EncodeTime(0, HeartbeatIntervalMinutes, 0, 0));
end;

function TWakaTimeHeartbeatSender.EnoughTimeHasPassed: Boolean;
begin
  Result := Now - FLastSentTime > EncodeTime(0, HeartbeatIntervalMinutes, 0, 0);
  TWakaTimeLogger.Log('EnoughTimeHasPassed: '+ BoolToStr(Result, True));
end;

function TWakaTimeHeartbeatSender.CurrentlyFocusedFileHasChanged(const FileName: string): Boolean;
begin
  Result := FileName <> FLastSentFile;
  TWakaTimeLogger.Log('CurrentlyFocusedFileHasChanged: '+ BoolToStr(Result, True));
end;

function TWakaTimeHeartbeatSender.CategoryHasChanged(const Category: string): Boolean;
begin
  Result := Category <> FLastSentCategory;
  TWakaTimeLogger.Log('CategoryHasChanged: '+ BoolToStr(Result, True));
end;

procedure TWakaTimeHeartbeatSender.SendHeartbeat(const FileName: string; ProjectName: string;
  TotalLines: Integer; IsFileSavedEvent: Boolean; const Personality: string = '';
  Activity: TWakaTimeActivity = waCoding; LineNo: Integer = 0; CursorPos: Integer = 0);
var
  EditorPersonality, Category: string;
begin
  Category := ActivityToCategory(Activity);
  if EnoughTimeHasPassed or CurrentlyFocusedFileHasChanged(FileName) or CategoryHasChanged(Category) or IsFileSavedEvent then
  begin
    if Personality <> '' then
      EditorPersonality := Personality
    else
      EditorPersonality := WakaSettings.IDEPersonality;

    TSendHeartbeatThread.Create(WakaSettings.CLIPath, WakaSettings.ApiKey, EditorPersonality,
      FileName, ProjectName, FileName <> '', TotalLines, IsFileSavedEvent, Category, LineNo, CursorPos);

    // Update the last sent file, category and time
    FLastSentFile := FileName;
    FLastSentCategory := Category;
    FLastSentTime := Now;
  end;
end;

end.

unit WakaTimeTodayStats;

interface

uses
  Classes, SysUtils;

type
  TWakaTimeTodayThread = class(TThread)
  private
    FCLIPath: string;
    FReady: Boolean;
    FResultText: string;
  protected
    procedure Execute; override;
  public
    constructor Create(const CLIPath: string);
    function IsReady: Boolean;
    function ResultText: string;
  end;

function FormatTodayStats(const RawOutput: string): string;

implementation

uses
  WakaTimeCLIInstaller, WakaTimeLogger, WakaTimeCommandBuilder;

function FormatTodayStats(const RawOutput: string): string;
begin
  Result := Trim(RawOutput);
  if Result = '' then
    Result := 'No coding activity logged today yet';
end;

constructor TWakaTimeTodayThread.Create(const CLIPath: string);
begin
  inherited Create(False);
  FreeOnTerminate := False;
  FReady := False;
  FResultText := '';
  FCLIPath := IncludeTrailingPathDelimiter(CLIPath);
end;

function TWakaTimeTodayThread.IsReady: Boolean;
begin
  Result := FReady;
end;

function TWakaTimeTodayThread.ResultText: string;
begin
  Result := FResultText;
end;

procedure TWakaTimeTodayThread.Execute;
var
  Installer: TWakaTimeCLIInstaller;
  RawOutput: string;
begin
  RawOutput := '';
  try
    if FileExists(FCLIPath + 'wakatime-cli.exe') then
    begin
      Installer := TWakaTimeCLIInstaller.Create(FCLIPath);
      try
        RawOutput := Installer.RunAndWait(QuoteWindowsArg(FCLIPath + 'wakatime-cli.exe') + ' --today');
        FResultText := FormatTodayStats(RawOutput);
      finally
        Installer.Free;
      end;
    end
    else
      FResultText := 'wakatime-cli is not installed yet';
  except
    on E: Exception do
    begin
      TWakaTimeLogger.Log('Error fetching today stats: ' + E.Message);
      FResultText := 'Unable to fetch today stats';
    end;
  end;
  FReady := True;
end;

end.

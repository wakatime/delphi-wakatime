unit WakaTimeCommandBuilder;

interface

type
  TWakaTimeActivity = (waCoding, waBuilding, waDebugging, waDesigning);

function QuoteWindowsArg(const Arg: string): string;
function BuildPluginUserAgent(const DelphiVersion, PluginVersion, Personality: string): string;
function ActivityToCategory(Activity: TWakaTimeActivity): string;
function BuildHeartbeatCommandLine(const FileName, ProjectName, PluginUserAgent: string;
  TotalLines: Integer; IsWrite: Boolean; const Category: string = '';
  LineNo: Integer = 0; CursorPos: Integer = 0): string;

implementation

uses
  SysUtils;

function QuoteWindowsArg(const Arg: string): string;
var
  I, BackslashCount: Integer;
begin
  // Always quote so empty strings and spaces are preserved as a single argument
  Result := '"';
  BackslashCount := 0;
  for I := 1 to Length(Arg) do
  begin
    if Arg[I] = '\' then
      Inc(BackslashCount)
    else if Arg[I] = '"' then
    begin
      // Backslashes before a quote must be doubled, and the quote escaped
      Result := Result + StringOfChar('\', BackslashCount * 2 + 1) + '"';
      BackslashCount := 0;
    end
    else
    begin
      Result := Result + StringOfChar('\', BackslashCount) + Arg[I];
      BackslashCount := 0;
    end;
  end;
  // Trailing backslashes must be doubled before the closing quote
  Result := Result + StringOfChar('\', BackslashCount * 2) + '"';
end;

function BuildPluginUserAgent(const DelphiVersion, PluginVersion, Personality: string): string;
begin
  if SameText(Personality, 'cppbuilder') then
    Result := 'delphi/' + DelphiVersion + ' cppbuilder-wakatime/' + PluginVersion
  else
    Result := 'delphi/' + DelphiVersion + ' delphi-wakatime/' + PluginVersion;
end;

function ActivityToCategory(Activity: TWakaTimeActivity): string;
begin
  case Activity of
    waBuilding:  Result := 'building';
    waDebugging: Result := 'debugging';
    waDesigning: Result := 'designing';
  else
    Result := '';
  end;
end;

function BuildHeartbeatCommandLine(const FileName, ProjectName, PluginUserAgent: string;
  TotalLines: Integer; IsWrite: Boolean; const Category: string = '';
  LineNo: Integer = 0; CursorPos: Integer = 0): string;
begin
  Result := '--entity ' + QuoteWindowsArg(FileName) +
    ' --lines-in-file ' + IntToStr(TotalLines);

  if ProjectName <> '' then
    Result := Result + ' --alternate-project ' + QuoteWindowsArg(ProjectName);

  Result := Result + ' --plugin ' + QuoteWindowsArg(PluginUserAgent);

  if IsWrite then
    Result := Result + ' --write';

  if Category <> '' then
    Result := Result + ' --category ' + QuoteWindowsArg(Category);

  if LineNo > 0 then
    Result := Result + ' --lineno ' + IntToStr(LineNo);

  if CursorPos > 0 then
    Result := Result + ' --cursorpos ' + IntToStr(CursorPos);
end;

end.

unit TestWakaTimeCommandBuilder;

interface

uses
  TestFramework;

type
  TCommandBuilderTests = class(TTestCase)
  published
    procedure TestQuoteWindowsArgWithSpacesAndEquals;
    procedure TestQuoteWindowsArgWithTrailingBackslash;
    procedure TestQuoteWindowsArgWithEmbeddedQuotes;
    procedure TestBuildPluginUserAgentDelphi;
    procedure TestBuildPluginUserAgentCppBuilder;
    procedure TestBuildHeartbeatCommandLinePreservesEqualsAndSpaces;
    procedure TestBuildHeartbeatCommandLineWithoutProject;
    procedure TestActivityToCategory;
    procedure TestBuildHeartbeatCommandLineWithCategoryAndCursor;
  end;

implementation

uses
  SysUtils, WakaTimeCommandBuilder;

procedure TCommandBuilderTests.TestQuoteWindowsArgWithSpacesAndEquals;
begin
  CheckEquals('"C:\Projects\api=v2\My Unit.pas"', QuoteWindowsArg('C:\Projects\api=v2\My Unit.pas'));
  CheckEquals('""', QuoteWindowsArg(''));
end;

procedure TCommandBuilderTests.TestQuoteWindowsArgWithTrailingBackslash;
begin
  CheckEquals('"C:\Projects\My App\\"', QuoteWindowsArg('C:\Projects\My App\'));
end;

procedure TCommandBuilderTests.TestQuoteWindowsArgWithEmbeddedQuotes;
begin
  CheckEquals('"say \"hi\""', QuoteWindowsArg('say "hi"'));
end;

procedure TCommandBuilderTests.TestBuildPluginUserAgentDelphi;
begin
  CheckEquals('delphi/13.0 delphi-wakatime/1.6.0', BuildPluginUserAgent('13.0', '1.6.0', 'delphi'));
end;

procedure TCommandBuilderTests.TestBuildPluginUserAgentCppBuilder;
begin
  CheckEquals('delphi/13.0 cppbuilder-wakatime/1.6.0', BuildPluginUserAgent('13.0', '1.6.0', 'cppbuilder'));
end;

procedure TCommandBuilderTests.TestBuildHeartbeatCommandLinePreservesEqualsAndSpaces;
var
  Cmd: string;
begin
  Cmd := BuildHeartbeatCommandLine('C:\Work\repo=main\Unit1.pas', 'My Project=v1', 'delphi/13.0 delphi-wakatime/1.6.0', 120, True);
  CheckEquals('--entity "C:\Work\repo=main\Unit1.pas" --lines-in-file 120 --alternate-project "My Project=v1" --plugin "delphi/13.0 delphi-wakatime/1.6.0" --write', Cmd);
end;

procedure TCommandBuilderTests.TestBuildHeartbeatCommandLineWithoutProject;
var
  Cmd: string;
begin
  Cmd := BuildHeartbeatCommandLine('C:\Work\Unit1.pas', '', 'delphi/13.0 delphi-wakatime/1.6.0', 10, False);
  CheckEquals('--entity "C:\Work\Unit1.pas" --lines-in-file 10 --plugin "delphi/13.0 delphi-wakatime/1.6.0"', Cmd);
  CheckEquals(0, Pos('--write', Cmd));
  CheckEquals(0, Pos('--alternate-project', Cmd));
end;

procedure TCommandBuilderTests.TestActivityToCategory;
begin
  CheckEquals('', ActivityToCategory(waCoding));
  CheckEquals('building', ActivityToCategory(waBuilding));
  CheckEquals('debugging', ActivityToCategory(waDebugging));
  CheckEquals('designing', ActivityToCategory(waDesigning));
end;

procedure TCommandBuilderTests.TestBuildHeartbeatCommandLineWithCategoryAndCursor;
var
  Cmd: string;
begin
  Cmd := BuildHeartbeatCommandLine('C:\Work\Unit1.pas', 'MyProject', 'delphi/13.0 delphi-wakatime/1.6.0', 50, False, 'building', 15, 8);
  CheckEquals('--entity "C:\Work\Unit1.pas" --lines-in-file 50 --alternate-project "MyProject" --plugin "delphi/13.0 delphi-wakatime/1.6.0" --category "building" --lineno 15 --cursorpos 8', Cmd);
end;

initialization
  RegisterTest(TCommandBuilderTests.Suite);

end.

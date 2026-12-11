unit TestWakaTimeTodayStats;

interface

uses
  TestFramework;

type
  TTodayStatsTests = class(TTestCase)
  published
    procedure TestFormatTodayStatsTrimsOutput;
    procedure TestFormatTodayStatsEmptyOutput;
  end;

implementation

uses
  WakaTimeTodayStats;

procedure TTodayStatsTests.TestFormatTodayStatsTrimsOutput;
begin
  CheckEquals('2 hrs 15 mins', FormatTodayStats(#13#10'  2 hrs 15 mins  ' + #13#10));
  CheckEquals('45 mins', FormatTodayStats('45 mins'));
end;

procedure TTodayStatsTests.TestFormatTodayStatsEmptyOutput;
begin
  CheckEquals('No coding activity logged today yet', FormatTodayStats('   ' + #13#10));
  CheckEquals('No coding activity logged today yet', FormatTodayStats(''));
end;

initialization
  RegisterTest(TTodayStatsTests.Suite);

end.

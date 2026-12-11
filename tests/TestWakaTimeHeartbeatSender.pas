unit TestWakaTimeHeartbeatSender;

interface

uses
  TestFramework;

type
  THeartbeatSenderTests = class(TTestCase)
  published
    procedure TestThrottlesRepeatedFileWithinTwoMinutes;
    procedure TestSendsWhenFileChanges;
    procedure TestSendsWhenCategoryChanges;
    procedure TestWriteAlwaysSends;
    procedure TestSendsAfterTwoMinutes;
  end;

implementation

uses
  SysUtils, WakaTimeHeartbeatSender;

procedure THeartbeatSenderTests.TestThrottlesRepeatedFileWithinTwoMinutes;
var
  T0, T1: TDateTime;
begin
  T0 := EncodeDate(2026, 12, 10) + EncodeTime(10, 0, 0, 0);
  T1 := T0 + EncodeTime(0, 1, 59, 0);
  CheckFalse(ShouldSendHeartbeat(T0, T1, 'C:\A.pas', '', 'C:\A.pas', '', False));
end;

procedure THeartbeatSenderTests.TestSendsWhenFileChanges;
var
  T0, T1: TDateTime;
begin
  T0 := EncodeDate(2026, 12, 10) + EncodeTime(10, 0, 0, 0);
  T1 := T0 + EncodeTime(0, 0, 5, 0);
  CheckTrue(ShouldSendHeartbeat(T0, T1, 'C:\A.pas', '', 'C:\B.pas', '', False));
end;

procedure THeartbeatSenderTests.TestSendsWhenCategoryChanges;
var
  T0, T1: TDateTime;
begin
  T0 := EncodeDate(2026, 12, 10) + EncodeTime(10, 0, 0, 0);
  T1 := T0 + EncodeTime(0, 0, 5, 0);
  CheckTrue(ShouldSendHeartbeat(T0, T1, 'C:\A.pas', '', 'C:\A.pas', 'building', False));
  CheckFalse(ShouldSendHeartbeat(T0, T1, 'C:\A.pas', 'building', 'C:\A.pas', 'building', False));
end;

procedure THeartbeatSenderTests.TestWriteAlwaysSends;
var
  T0, T1: TDateTime;
begin
  T0 := EncodeDate(2026, 12, 10) + EncodeTime(10, 0, 0, 0);
  T1 := T0 + EncodeTime(0, 0, 1, 0);
  CheckTrue(ShouldSendHeartbeat(T0, T1, 'C:\A.pas', '', 'C:\A.pas', '', True));
end;

procedure THeartbeatSenderTests.TestSendsAfterTwoMinutes;
var
  T0, T1: TDateTime;
begin
  T0 := EncodeDate(2026, 12, 10) + EncodeTime(10, 0, 0, 0);
  T1 := T0 + EncodeTime(0, 2, 1, 0);
  CheckTrue(ShouldSendHeartbeat(T0, T1, 'C:\A.pas', '', 'C:\A.pas', '', False));
end;

initialization
  RegisterTest(THeartbeatSenderTests.Suite);

end.

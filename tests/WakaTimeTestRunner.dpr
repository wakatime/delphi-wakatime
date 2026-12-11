program WakaTimeTestRunner;

{$APPTYPE CONSOLE}

uses
  SysUtils,
  TextTestRunner,
  TestFramework,
  TestWakaTimeCommandBuilder in 'TestWakaTimeCommandBuilder.pas',
  TestWakaTimeSettings in 'TestWakaTimeSettings.pas',
  TestWakaTimeCLIInstaller in 'TestWakaTimeCLIInstaller.pas',
  TestWakaTimeHeartbeatSender in 'TestWakaTimeHeartbeatSender.pas',
  TestWakaTimeTodayStats in 'TestWakaTimeTodayStats.pas',
  TestWakaSettingsForm in 'TestWakaSettingsForm.pas',
  TestWakaTimeNotifier in 'TestWakaTimeNotifier.pas';

var
  ExitBehavior: TRunnerExitBehavior;
begin
  if FindCmdLineSwitch('h', ['-', '/'], True) then
    ExitBehavior := rxbHaltOnFailures
  else
    ExitBehavior := rxbContinue;

  TextTestRunner.RunRegisteredTests(ExitBehavior);
end.

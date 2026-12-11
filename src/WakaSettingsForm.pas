unit WakaSettingsForm;

interface

uses
  Windows, Messages, SysUtils, Variants, Classes, Graphics, Controls, Forms,
  Dialogs, StdCtrls, ExtCtrls, Buttons, Menus, ToolsApi, WakaTimeLogger, WakaTimeTodayStats;

type
  TWakaTimeSettingsForm = class(TForm)
    ButtonOk: TBitBtn;
    ButtonCancel: TBitBtn;
    Label1: TLabel;
    EditApiKey: TEdit;
    CheckBoxDebugMode: TCheckBox;
    LabelToday: TLabel;
  private
    FTodayThread: TWakaTimeTodayThread;
    FTodayPoller: TTimer;
    procedure OnTodayPollerTimer(Sender: TObject);
  public
    procedure StartTodayStats;
    destructor Destroy; override;
  end;

  TWakaTimeMenu = class(TMenuItem)
  public
    constructor Create(AOwner: TComponent); override;
    procedure OpenSettingsMenuClick(Sender: TObject);
  end;

  TWakaTimeTimer = class(TTimer)
  public
    constructor Create(AOwner: TComponent); override;
    procedure OnCreationTimerTriggered(Sender: TObject);
  end;

var
  WakaTimeSettingsForm: TWakaTimeSettingsForm;

function IsToolsMenuCaption(const ACaption: string): Boolean;
function FindToolsMenuInItems(RootItem: TMenuItem): TMenuItem;
function GetIDEToolsMenu: TMenuItem;
procedure Register;

implementation

uses
  IniFiles, WakaTimeSettings;

var
  WakaTimeMenuItem: TMenuItem = nil;
  MenuCreationTimer: TWakaTimeTimer = nil;

{$R *.dfm}

function StripMenuAccelerator(const ACaption: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(ACaption) do
  begin
    if ACaption[I] = '&' then
      Continue;
    Result := Result + ACaption[I];
  end;
  Result := Trim(Result);
end;

function IsToolsMenuCaption(const ACaption: string): Boolean;
const
  LocalizedToolsCaptions: array[0..11] of string = (
    'Tools', 'Ferramentas', 'Extras', 'Outils', 'Herramientas',
    'Strumenti', 'Hulpmiddelen', 'Инструменты', 'ツール', '工具', '도구', 'Zütem'
  );
var
  CleanCaption: string;
  I: Integer;
begin
  CleanCaption := StripMenuAccelerator(ACaption);
  for I := Low(LocalizedToolsCaptions) to High(LocalizedToolsCaptions) do
    if SameText(CleanCaption, LocalizedToolsCaptions[I]) then
    begin
      Result := True;
      Exit;
    end;
  Result := False;
end;

function FindToolsMenuInItems(RootItem: TMenuItem): TMenuItem;
var
  Item: TMenuItem;
  I: Integer;
begin
  Result := nil;
  if not Assigned(RootItem) then
    Exit;

  // Prefer the locale-independent component Name used by RAD Studio ('ToolsMenu' or 'Tools')
  for I := 0 to RootItem.Count - 1 do
  begin
    Item := RootItem.Items[I];
    if Assigned(Item) and (SameText(Item.Name, 'ToolsMenu') or SameText(Item.Name, 'Tools')) then
    begin
      Result := Item;
      Exit;
    end;
  end;

  // Fallback to localized captions on IDEs where the component name differs
  for I := 0 to RootItem.Count - 1 do
  begin
    Item := RootItem.Items[I];
    if Assigned(Item) and IsToolsMenuCaption(Item.Caption) then
    begin
      Result := Item;
      Exit;
    end;
  end;
end;

function GetIDEToolsMenu: TMenuItem;
var
  MainMenu: TMainMenu;
begin
  Result := nil;
  if not Assigned(BorlandIDEServices) then
    Exit;

  MainMenu := (BorlandIDEServices as INTAServices).MainMenu;
  if Assigned(MainMenu) then
    Result := FindToolsMenuInItems(MainMenu.Items);
end;

procedure AddWakaTimeMenuItem;
var
  ToolsMenu: TMenuItem;
begin
  if Assigned(WakaTimeMenuItem) then
    Exit;

  ToolsMenu := GetIDEToolsMenu;
  if Assigned(ToolsMenu) then
  begin
    WakaTimeMenuItem := TWakaTimeMenu.Create(ToolsMenu);
    ToolsMenu.Add(WakaTimeMenuItem);
  end;
end;

procedure Register;
begin
  if MenuCreationTimer = nil then
  begin
    MenuCreationTimer := TWakaTimeTimer.Create(nil);
    TWakaTimeLogger.Log('WakaTimeTimer Created');
  end;
end;

{ TWakaTimeMenu }

constructor TWakaTimeMenu.Create(AOwner: TComponent);
begin
  inherited;
  Caption := 'WakaTime Settings';
  OnClick := OpenSettingsMenuClick;
end;

procedure TWakaTimeMenu.OpenSettingsMenuClick(Sender: TObject);
var
  SettingsForm: TWakaTimeSettingsForm;
begin
  SettingsForm := TWakaTimeSettingsForm.Create(nil);
  try
    SettingsForm.EditApiKey.Text := WakaSettings.ApiKey;
    SettingsForm.CheckBoxDebugMode.Checked := WakaSettings.Debug;
    SettingsForm.StartTodayStats;

    if SettingsForm.ShowModal = mrOk then
    begin
      WakaSettings.ApiKey := SettingsForm.EditApiKey.Text;
      WakaSettings.Debug := SettingsForm.CheckBoxDebugMode.Checked;
      WakaSettings.Save;
    end;
  finally
    SettingsForm.Free;
  end;
end;

procedure TWakaTimeSettingsForm.StartTodayStats;
begin
  LabelToday.Caption := 'Today: loading coding activity...';
  FTodayThread := TWakaTimeTodayThread.Create(WakaSettings.CLIPath);
  FTodayPoller := TTimer.Create(Self);
  FTodayPoller.Interval := 250;
  FTodayPoller.OnTimer := OnTodayPollerTimer;
  FTodayPoller.Enabled := True;
end;

procedure TWakaTimeSettingsForm.OnTodayPollerTimer(Sender: TObject);
begin
  if Assigned(FTodayThread) and FTodayThread.IsReady then
  begin
    FTodayPoller.Enabled := False;
    LabelToday.Caption := 'Today: ' + FTodayThread.ResultText;
  end;
end;

destructor TWakaTimeSettingsForm.Destroy;
begin
  FreeAndNil(FTodayPoller);
  if Assigned(FTodayThread) then
  begin
    FTodayThread.WaitFor;
    FreeAndNil(FTodayThread);
  end;
  inherited Destroy;
end;

procedure RemoveWakaTimeMenuItem;
var
  ToolsMenu: TMenuItem;
begin
  if Assigned(WakaTimeMenuItem) then
  begin
    ToolsMenu := GetIDEToolsMenu;
    if Assigned(ToolsMenu) then
      ToolsMenu.Remove(WakaTimeMenuItem);
    FreeAndNil(WakaTimeMenuItem);
  end;
end;

{ TWakaTimeTimer }

constructor TWakaTimeTimer.Create(AOwner: TComponent);
begin
  inherited;
  Interval := 500;  // 500 ms delay
  OnTimer := OnCreationTimerTriggered;
end;

procedure TWakaTimeTimer.OnCreationTimerTriggered(Sender: TObject);
var
  ToolsMenu: TMenuItem;
begin
  // Disable the timer.
  MenuCreationTimer.Enabled := False;

  ToolsMenu := GetIDEToolsMenu;

  if Assigned(ToolsMenu) then
    AddWakaTimeMenuItem
  else
    MenuCreationTimer.Enabled := True;
end;

initialization

finalization
  FreeAndNil(MenuCreationTimer);
  RemoveWakaTimeMenuItem;

end.

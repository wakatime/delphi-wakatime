unit TestWakaSettingsForm;

interface

uses
  TestFramework;

type
  TSettingsFormMenuTests = class(TTestCase)
  published
    procedure TestIsToolsMenuCaption;
    procedure TestFindToolsMenuByInternalName;
    procedure TestFindToolsMenuByLocalizedCaptionFallback;
    procedure TestFindToolsMenuReturnsNilWhenMissing;
  end;

implementation

uses
  Menus, WakaSettingsForm;

procedure TSettingsFormMenuTests.TestIsToolsMenuCaption;
begin
  CheckTrue(IsToolsMenuCaption('&Tools'));
  CheckTrue(IsToolsMenuCaption('&Ferramentas'));
  CheckTrue(IsToolsMenuCaption('Extras'));
  CheckTrue(IsToolsMenuCaption('&Outils'));
  CheckFalse(IsToolsMenuCaption('&File'));
  CheckFalse(IsToolsMenuCaption('&Arquivo'));
end;

procedure TSettingsFormMenuTests.TestFindToolsMenuByInternalName;
var
  MainMenu: TMainMenu;
  ToolsItem, Found: TMenuItem;
begin
  MainMenu := TMainMenu.Create(nil);
  try
    ToolsItem := TMenuItem.Create(MainMenu);
    ToolsItem.Name := 'ToolsMenu';
    ToolsItem.Caption := '&Ferramentas';
    MainMenu.Items.Add(ToolsItem);

    Found := FindToolsMenuInItems(MainMenu.Items);
    CheckTrue(Found = ToolsItem);
  finally
    MainMenu.Free;
  end;
end;

procedure TSettingsFormMenuTests.TestFindToolsMenuByLocalizedCaptionFallback;
var
  MainMenu: TMainMenu;
  FileItem, ToolsItem, Found: TMenuItem;
begin
  MainMenu := TMainMenu.Create(nil);
  try
    FileItem := TMenuItem.Create(MainMenu);
    FileItem.Name := 'FileMenu';
    FileItem.Caption := '&Arquivo';
    MainMenu.Items.Add(FileItem);

    ToolsItem := TMenuItem.Create(MainMenu);
    ToolsItem.Name := 'CustomMenu123';
    ToolsItem.Caption := '&Herramientas';
    MainMenu.Items.Add(ToolsItem);

    Found := FindToolsMenuInItems(MainMenu.Items);
    CheckTrue(Found = ToolsItem);
  finally
    MainMenu.Free;
  end;
end;

procedure TSettingsFormMenuTests.TestFindToolsMenuReturnsNilWhenMissing;
var
  MainMenu: TMainMenu;
  FileItem: TMenuItem;
begin
  MainMenu := TMainMenu.Create(nil);
  try
    FileItem := TMenuItem.Create(MainMenu);
    FileItem.Name := 'FileMenu';
    FileItem.Caption := '&File';
    MainMenu.Items.Add(FileItem);

    CheckTrue(FindToolsMenuInItems(MainMenu.Items) = nil);
    CheckTrue(FindToolsMenuInItems(nil) = nil);
  finally
    MainMenu.Free;
  end;
end;

initialization
  RegisterTest(TSettingsFormMenuTests.Suite);

end.

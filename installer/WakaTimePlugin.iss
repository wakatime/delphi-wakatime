#define AppName "WakaTime Plugin for RAD Studio / Delphi"
#ifndef MyAppVersion
  #define MyAppVersion "1.6.0"
#endif
#define AppVersion MyAppVersion
#define AppPublisher "Diego Garcia / WakaTime"
#define AppURL "https://github.com/wakatime/delphi-wakatime"

[Setup]
AppId={{8F6C4A2E-9B1D-4E7A-A5C3-1D2E3F4A5B6C}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher={#AppPublisher}
AppPublisherURL={#AppURL}
DefaultDirName={commonappdata}\WakaTime\delphi-wakatime
DisableProgramGroupPage=yes
OutputDir=..\dist\installer
OutputBaseFilename=WakaTimePlugin-{#AppVersion}-Setup
Compression=lzma2
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=admin
UninstallDisplayName={#AppName}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "brazilianportuguese"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Files]
; Prebuilt BPLs produced by scripts\build-packages.ps1 into dist\1.6.0\
Source: "..\dist\{#AppVersion}\WakaTimePlugin11_3\win32\WakaTimePlugin11_3.bpl"; DestDir: "{commonappdata}\Embarcadero\Studio\22.0\Bpl"; Flags: ignoreversion skipifsourcedoesntexist
Source: "..\dist\{#AppVersion}\WakaTimePlugin12_0\win32\WakaTimePlugin12_0.bpl"; DestDir: "{commonappdata}\Embarcadero\Studio\23.0\Bpl"; Flags: ignoreversion skipifsourcedoesntexist
Source: "..\dist\{#AppVersion}\WakaTimePlugin13_0\win32\WakaTimePlugin13_0.bpl"; DestDir: "{commonappdata}\Embarcadero\Studio\37.0\Bpl"; Flags: ignoreversion skipifsourcedoesntexist
Source: "..\dist\{#AppVersion}\WakaTimePlugin13_0\win64\WakaTimePlugin13_0.bpl"; DestDir: "{commonappdata}\Embarcadero\Studio\37.0\Bpl\Win64"; Flags: ignoreversion skipifsourcedoesntexist

[Run]
; Register the BPLs automatically into the installed RAD Studio versions via registry KnownPackages
Filename: "{cmd}"; Parameters: "/c reg add ""HKLM\SOFTWARE\WOW6432Node\Embarcadero\BDS\22.0\KnownPackages"" /v ""{commonappdata}\Embarcadero\Studio\22.0\Bpl\WakaTimePlugin11_3.bpl"" /t REG_SZ /d ""WakaTime Plugin"" /f"; Flags: runhidden; Check: IsBdsInstalled('22.0') and FileExists(ExpandConstant('{commonappdata}\Embarcadero\Studio\22.0\Bpl\WakaTimePlugin11_3.bpl'))
Filename: "{cmd}"; Parameters: "/c reg add ""HKLM\SOFTWARE\WOW6432Node\Embarcadero\BDS\23.0\KnownPackages"" /v ""{commonappdata}\Embarcadero\Studio\23.0\Bpl\WakaTimePlugin12_0.bpl"" /t REG_SZ /d ""WakaTime Plugin"" /f"; Flags: runhidden; Check: IsBdsInstalled('23.0') and FileExists(ExpandConstant('{commonappdata}\Embarcadero\Studio\23.0\Bpl\WakaTimePlugin12_0.bpl'))
Filename: "{cmd}"; Parameters: "/c reg add ""HKLM\SOFTWARE\WOW6432Node\Embarcadero\BDS\37.0\KnownPackages"" /v ""{commonappdata}\Embarcadero\Studio\37.0\Bpl\WakaTimePlugin13_0.bpl"" /t REG_SZ /d ""WakaTime Plugin (32-bit)"" /f"; Flags: runhidden; Check: IsBdsInstalled('37.0') and FileExists(ExpandConstant('{commonappdata}\Embarcadero\Studio\37.0\Bpl\WakaTimePlugin13_0.bpl'))
Filename: "{cmd}"; Parameters: "/c reg add ""HKLM\SOFTWARE\WOW6432Node\Embarcadero\BDS\37.0\KnownPackages"" /v ""{commonappdata}\Embarcadero\Studio\37.0\Bpl\Win64\WakaTimePlugin13_0.bpl"" /t REG_SZ /d ""WakaTime Plugin (64-bit)"" /f"; Flags: runhidden; Check: IsBdsInstalled('37.0') and FileExists(ExpandConstant('{commonappdata}\Embarcadero\Studio\37.0\Bpl\Win64\WakaTimePlugin13_0.bpl'))

[UninstallRun]
Filename: "{cmd}"; Parameters: "/c reg delete ""HKLM\SOFTWARE\WOW6432Node\Embarcadero\BDS\22.0\KnownPackages"" /v ""{commonappdata}\Embarcadero\Studio\22.0\Bpl\WakaTimePlugin11_3.bpl"" /f"; Flags: runhidden; RunOnceId: "Unreg11_3"
Filename: "{cmd}"; Parameters: "/c reg delete ""HKLM\SOFTWARE\WOW6432Node\Embarcadero\BDS\23.0\KnownPackages"" /v ""{commonappdata}\Embarcadero\Studio\23.0\Bpl\WakaTimePlugin12_0.bpl"" /f"; Flags: runhidden; RunOnceId: "Unreg12_0"
Filename: "{cmd}"; Parameters: "/c reg delete ""HKLM\SOFTWARE\WOW6432Node\Embarcadero\BDS\37.0\KnownPackages"" /v ""{commonappdata}\Embarcadero\Studio\37.0\Bpl\WakaTimePlugin13_0.bpl"" /f"; Flags: runhidden; RunOnceId: "Unreg13_0_32"
Filename: "{cmd}"; Parameters: "/c reg delete ""HKLM\SOFTWARE\WOW6432Node\Embarcadero\BDS\37.0\KnownPackages"" /v ""{commonappdata}\Embarcadero\Studio\37.0\Bpl\Win64\WakaTimePlugin13_0.bpl"" /f"; Flags: runhidden; RunOnceId: "Unreg13_0_64"

[Code]
function IsBdsInstalled(const BdsVersion: string): Boolean;
begin
  Result := RegKeyExists(HKLM, 'SOFTWARE\WOW6432Node\Embarcadero\BDS\' + BdsVersion);
end;

[Setup]
AppId=awsRazin.Folio.Windows
AppName=Folio
AppVersion=1.3.0
AppPublisher=awsRazin
AppPublisherURL=https://github.com/awsRazin/Folio
DefaultDirName={localappdata}\Programs\Folio
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputDir=dist
OutputBaseFilename=Folio-Windows-Setup
WizardStyle=modern
SetupIconFile=windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\folio.exe
Compression=lzma2
SolidCompression=yes
DisableProgramGroupPage=yes

[Files]
Source: "build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Folio"; Filename: "{app}\folio.exe"
Name: "{autodesktop}\Folio"; Filename: "{app}\folio.exe"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; Flags: unchecked

[Run]
Filename: "{app}\folio.exe"; Description: "Open Folio"; Flags: nowait postinstall skipifsilent

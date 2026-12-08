#ifndef AppVersion
  #error Set AppVersion when invoking ISCC.
#endif
#ifndef PublishDir
  #error Set PublishDir when invoking ISCC.
#endif

[Setup]
AppId={{AC360A50-7F95-4BC8-A209-72BF0623C792}
AppName=Thermal Monitor
AppVersion={#AppVersion}
AppPublisher=Raz Maz
AppPublisherURL=https://github.com/razmazlih/mac-thermal-monitor
AppSupportURL=https://github.com/razmazlih/mac-thermal-monitor/issues
DefaultDirName={localappdata}\Programs\Thermal Monitor
DefaultGroupName=Thermal Monitor
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.19045
AppMutex=Local\Razmaz.ThermalMonitor.Windows
SetupIconFile=..\ThermalMonitor\ThermalMonitor.ico
UninstallDisplayIcon={app}\ThermalMonitor.exe
OutputBaseFilename=ThermalMonitor-Windows-x64-Setup
VersionInfoVersion={#AppVersion}
VersionInfoProductName=Thermal Monitor
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Files]
Source: "{#PublishDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Thermal Monitor"; Filename: "{app}\ThermalMonitor.exe"; WorkingDir: "{app}"

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueName: "ThermalMonitorWindows"; Flags: dontcreatekey uninsdeletevalue

[Run]
Filename: "{app}\ThermalMonitor.exe"; Description: "Open Thermal Monitor"; Flags: nowait postinstall skipifsilent

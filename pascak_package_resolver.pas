unit pascak_package_resolver;

{$MODE OBJFPC}{$H+}

interface

uses
  SysUtils, Classes,
  pascak_pkg;

function IsPackageImport(const S: string): Boolean;
function FindProjectRoot(const StartDir: string): string;
function ResolvePackageImport(const ImportPath, CallerFile: string): string;

implementation

uses
  StrUtils;

function IsPackageImport(const S: string): Boolean; inline;
begin
  Result := (Length(S) > 2) and (S[1] = '@') and (Pos('/', S) > 2);
end;

function FindProjectRoot(const StartDir: string): string;
var
  Dir, Parent: string;
  Levels: Integer;
begin
  Result := '';
  if StartDir = '' then Exit;
  try
    Dir := ExpandFileName(StartDir);
  except
    Exit;
  end;
  Levels := 0;
  while (Dir <> '') and (Dir <> '/') and (Levels < 20) do
  begin
    if FileExists(IncludeTrailingPathDelimiter(Dir) + 'pascak.json') and
       DirectoryExists(IncludeTrailingPathDelimiter(Dir) + 'packages') then
      Exit(Dir);
    Parent := ExtractFileDir(Dir);
    if (Parent = '') or (Parent = Dir) then Break;
    Dir := Parent;
    Inc(Levels);
  end;
end;

function ResolvePackageImport(const ImportPath, CallerFile: string): string;
var
  Parts: TStringArray;
  PkgName, SubPath: string;
  BaseDir, PkgDir, ManifestPath, MainFile, Candidate: string;
  M: TPSManifest;
  CallerDir: string;
begin
  Result := '';
  Parts := ImportPath.Split(['/']);
  if Length(Parts) < 2 then Exit;

  PkgName := Parts[0] + '/' + Parts[1];
  if Length(Parts) >= 3 then
    SubPath := Copy(ImportPath, Length(PkgName) + 2, Length(ImportPath))
  else
    SubPath := '';

  if CallerFile <> '' then
    CallerDir := ExtractFilePath(ExpandFileName(CallerFile))
  else
    CallerDir := GetCurrentDir;

  BaseDir := FindProjectRoot(CallerDir);
  if BaseDir = '' then
  begin
    if DirectoryExists(IncludeTrailingPathDelimiter(GetCurrentDir) + 'packages') then
      BaseDir := GetCurrentDir
    else
      Exit;
  end;

  PkgDir := IncludeTrailingPathDelimiter(BaseDir) + 'packages' +
            PathDelim + PkgName;
  if not DirectoryExists(PkgDir) then Exit;

  if SubPath <> '' then
  begin
    Candidate := IncludeTrailingPathDelimiter(PkgDir) + SubPath;
    if not EndsStr('.pas', Candidate) then
      Candidate := Candidate + '.pas';
    if FileExists(Candidate) then
      Exit(ExpandFileName(Candidate));
    Exit;
  end;

  ManifestPath := IncludeTrailingPathDelimiter(PkgDir) + 'pascak.json';
  if not FileExists(ManifestPath) then Exit;

  M := TPSManifest.Create;
  try
    if not PSManifestLoad(ManifestPath, M) then Exit;
    MainFile := M.Main;
    if MainFile = '' then
      MainFile := 'main.pas';
    if not EndsStr('.pas', MainFile) then
      MainFile := MainFile + '.pas';
    Candidate := IncludeTrailingPathDelimiter(PkgDir) + MainFile;
    if FileExists(Candidate) then
      Result := ExpandFileName(Candidate);
  finally
    M.Free;
  end;
end;

end.
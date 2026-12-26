<#
A walk through nova-nix on Windows, from nothing to an install for every user.
Each step says what it shows, prints its command and runs it when you press
Enter. S skips a step and Q stops.

Run it in an elevated PowerShell window:

    powershell -ExecutionPolicy Bypass -File demo.ps1
    powershell -ExecutionPolicy Bypass -File demo.ps1 -Short
    powershell -ExecutionPolicy Bypass -File demo.ps1 -Part 4

-Short is the one for a call: install, a Rust project, a C++ game and the PC.
-Auto presses Enter by itself and leaves out what waits for a person.
#>
param([ValidateRange(1, 8)][int]$Part = 1, [switch]$Short, [switch]$Auto)

$installer = 'https://raw.githubusercontent.com/Novavero-AI/install-nova-nix/v1/install.ps1'
$folder = Join-Path $HOME 'nova-nix-demo'
$failed = [System.Collections.Generic.List[string]]::new()

function Update-Path {
    $env:Path = ([Environment]::GetEnvironmentVariable('Path', 'Machine'), [Environment]::GetEnvironmentVariable('Path', 'User')) -join ';'
}

function Show-Part([int]$Number, [string]$Title) {
    Write-Host "`n$('-' * 72)`n  $Number. $Title`n$('-' * 72)" -ForegroundColor Cyan
}

# -Fails: the step shows a command that is refused.
# -Person: the step opens a window, which -Auto does not wait for.
function Step([string]$Shows, [string]$Command, [switch]$Fails, [switch]$Person) {
    Write-Host "`n$Shows" -ForegroundColor White
    foreach ($line in $Command -split "`r?`n") { Write-Host "PS> $line" -ForegroundColor Yellow }
    if ($Auto) {
        if ($Person) { Write-Host '(left out)' -ForegroundColor DarkGray; return }
    } else {
        Write-Host '[Enter] run   [S] skip   [Q] stop ' -ForegroundColor DarkGray -NoNewline
        $key = [Console]::ReadKey($true).Key
        Write-Host ''
        if ($key -eq 'S') { return }
        if ($key -eq 'Q') { exit }
    }
    $global:LASTEXITCODE = 0
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $threw = $false
    # Out-Host keeps what a command prints out of what this function returns.
    try { . ([scriptblock]::Create($Command)) | Out-Host } catch { $threw = $true; Write-Host $_ -ForegroundColor Red }
    Update-Path
    if (($threw -or $LASTEXITCODE -ne 0) -ne [bool]$Fails) { $failed.Add($Command) }
    Write-Host ('({0:n1} s)' -f $clock.Elapsed.TotalSeconds) -ForegroundColor DarkGray
}

# What an earlier run left of a project. rd removes a link and not what it leads
# to, as a project's result is one into the store.
function Clear-Project([string]$Name) {
    if (Test-Path "$folder\$Name") { cmd /c rd /s /q "$folder\$Name" }
}

New-Item -ItemType Directory -Force $folder | Out-Null
Set-Location $folder
Update-Path

if ($Part -le 1) {
    Show-Part 1 'Install'
    Step 'One line installs it for you. No WSL and no compiler needed.' "irm $installer | iex"
    Step 'It runs.' 'nova-nix --version'
    Step 'It upgrades itself. This is what an upgrade would change now.' 'nova-nix upgrade --dry-run'
}
if ($Part -le 2 -and -not $Short) {
    Show-Part 2 'Run a program without installing it'
    Step 'Get GNU Hello, built from source with our own GCC, from the cache.' "nova-nix build '<nova-pkgs>' -A hello"
    Step 'Run it.' '.\result\bin\hello.exe'
}
if ($Part -le 3 -and -not $Short) {
    Show-Part 3 'Install programs, and go back'
    Step 'Add it to your profile.' 'nova-nix profile add ./result'
    Step 'Now it runs by its name.' 'hello'
    Step 'Add a second program, NASM.' "nova-nix profile add '<nova-pkgs>' -A nasm"
    Step 'It is there.' 'nasm --version'
    Step 'Every change is kept.' 'nova-nix profile history'
    Step 'Go back to before NASM.' 'nova-nix profile rollback'
    Step 'NASM is gone, and Hello is still there.' "nova-nix profile list; if (Get-Command nasm -ErrorAction SilentlyContinue) { 'nasm is still there' } else { 'no nasm' }"
}
if ($Part -le 4) {
    Show-Part 4 'Build a Rust project that has never seen Nix'
    Clear-Project 'hello-windows-main'
    Step 'Get the project.' @'
irm https://github.com/Novavero-AI/hello-windows/archive/refs/heads/main.tar.gz -OutFile rust.tar.gz
tar -xf rust.tar.gz
'@
    Set-Location "$folder\hello-windows-main" -ErrorAction SilentlyContinue
    Step 'init reads the project and writes its recipe.' 'nova-nix init'
    Step 'This is all it wrote.' 'Get-Content default.nix'
    Step 'Build it.' 'nova-nix build'
    Step 'Northern lights. Esc closes the window.' '.\result\bin\hello-windows.exe | Out-Null' -Person
    Set-Location $folder
}
if ($Part -le 5) {
    Show-Part 5 'Build a C++ game'
    Clear-Project 'aurora-bricks'
    Copy-Item -Recurse -Force (Join-Path $PSScriptRoot 'aurora-bricks') $folder
    Set-Location "$folder\aurora-bricks"
    Step 'A game made with CMake and SDL3. It names no folder of SDL3.' 'Get-Content CMakeLists.txt'
    Step 'init asks CMake itself what the project needs.' 'nova-nix init'
    Step 'It found SDL3 in our packages.' 'Get-Content default.nix'
    Step 'Build it.' 'nova-nix build'
    Step 'Make a folder that runs on a PC without nova-nix.' 'nova-nix bundle . -o Aurora-Bricks'
    Step 'The game and the DLLs it needs, ready to zip and send.' 'Get-ChildItem Aurora-Bricks -Recurse -File | ForEach-Object { "{0,8:n0} KB  {1}" -f ($_.Length / 1KB), $_.FullName.Substring((Resolve-Path Aurora-Bricks).Path.Length + 1) }'
    Step 'It plays by itself until you press Left or Right. Esc closes it.' 'Get-ChildItem Aurora-Bricks -Recurse -Filter aurora-bricks.exe | Select-Object -First 1 | ForEach-Object { & $_.FullName | Out-Null }' -Person
    Set-Location $folder
}
if ($Part -le 6) {
    Show-Part 6 'Set up Windows from one file'
    Copy-Item -Force (Join-Path $PSScriptRoot 'pc.nix') $folder
    # 0.24 has --dry-run in the place of pc plan.
    $preview = if ([version]((nova-nix --version) -replace '[^0-9.]') -ge [version]'0.24.0.0') { 'nova-nix pc switch .\pc.nix --dry-run' } else { 'nova-nix pc plan .\pc.nix' }
    Step 'The file: a program, dark mode, file extensions, Git and a variable.' 'Get-Content pc.nix'
    Step 'What would change.' $preview
    Step 'Change it, all of it or nothing.' 'nova-nix pc switch .\pc.nix'
    Step 'Windows is dark now, and Git has its settings.' 'Get-Content ~\.gitconfig'
    Step 'Ninja is there too.' 'ninja --version'
    Step 'Take everything back, as it was before.' 'nova-nix pc remove'
}
if ($Part -le 7 -and -not $Short) {
    Show-Part 7 'Install for every user, with a sandbox'
    Copy-Item -Force (Join-Path $PSScriptRoot 'sandbox.nix') $folder
    Step 'Take away the install for one user. The packages stay.' "& ([scriptblock]::Create((irm $installer))) -Uninstall"
    Step 'Install it for every user, with a service that does the building.' "& ([scriptblock]::Create((irm $installer))) -Daemon"
    Step 'The service runs.' 'Get-Service nova-nix'
    Step 'A build works in a folder of its own.' @'
nova-nix build sandbox.nix -A works
Get-Content result
'@
    Set-Content (Join-Path $HOME 'secret.txt') 'a file of yours'
    Step 'A build that reads a file of yours is stopped.' "nova-nix build sandbox.nix -A reads-your-file --argstr file '$($HOME -replace '\\', '/')/secret.txt'" -Fails
    Step 'So is one that goes online without saying what it fetches.' 'nova-nix build sandbox.nix -A goes-online' -Fails
    Remove-Item (Join-Path $HOME 'secret.txt')
}
if ($Part -le 8 -and -not $Short) {
    Show-Part 8 'Remove everything'
    Set-Location $HOME
    Step 'The service, its accounts, the program and the packages all go.' "& ([scriptblock]::Create((irm $installer))) -Daemon -Uninstall -RemoveStore"
    Step 'No store, no program and no service. Only the folder for settings, C:\ProgramData\nix, stays.' "Test-Path C:\nix, 'C:\Program Files\nova-nix'; Get-Service nova-nix* | Measure-Object | ForEach-Object Count"
}

Write-Host "`nThe end. The demo's files are in $folder." -ForegroundColor Cyan
if ($failed.Count) {
    Write-Host "$($failed.Count) step(s) did not go as they should:" -ForegroundColor Red
    $failed | ForEach-Object { Write-Host "  $_" }
    exit 1
}

$ErrorActionPreference = 'Stop'
$f = 'C:\Windows\System32\kernel32.dll'
$b = [IO.File]::ReadAllBytes($f)
$peoff = [BitConverter]::ToInt32($b, 0x3c)
$rich = -1
for ($i = 0x40; $i -lt $peoff - 4; $i++) { if ($b[$i] -eq 0x52 -and $b[$i+1] -eq 0x69 -and $b[$i+2] -eq 0x63 -and $b[$i+3] -eq 0x68) { $rich = $i; break } }
"RICH kernel32.dll: PE header at 0x{0:x}; 'Rich' marker at {1}" -f $peoff, $(if ($rich -ge 0) { '0x{0:x}' -f $rich } else { 'none' })
$ro = & 'C:\Program Files\LLVM\bin\llvm-readobj.exe' --file-headers --coff-exports --coff-debug-directory --coff-tls-directory --coff-load-config $f 2>&1
$ro | Select-String 'Characteristics|DllCharacteristics|Subsystem|MajorOperatingSystemVersion|PDBFileName|PDBGUID|PDBAge|Forwarder|Machine:' | Select-Object -First 12 | ForEach-Object { $_.Line.Trim() }
"EXPORTS total: " + ($ro | Select-String '^\s+Name: ').Count
"FORWARDERS: " + ($ro | Select-String 'ForwardedTo').Count
($ro | Select-String 'ForwardedTo') | Select-Object -First 3 | ForEach-Object { $_.Line.Trim() }
$sig = Get-AuthenticodeSignature $f
"SIGNATURE Status=" + $sig.Status + " SignerCertificate=" + $(if ($sig.SignerCertificate) { 'present' } else { 'none (catalog-signed: ' + $sig.IsOSBinary + ')' })
"SHA256 " + (Get-FileHash $f -Algorithm SHA256).Hash.Substring(0,16) + '...'
"FileVersion " + (Get-Item $f).VersionInfo.FileVersion
foreach ($n in @('C:\Windows\System32\kernel32.dll', 'C:\Windows\System32\cmd.exe', 'C:\Windows\System32\shell32.dll')) {
    $o = & 'C:\Program Files\LLVM\bin\llvm-readobj.exe' --file-headers $n 2>&1
    $v = ($o | Select-String 'ImageBase|MajorLinkerVersion|MinorLinkerVersion' | ForEach-Object { ($_.Line.Trim() -split ': ')[1] }) -join ' '
    "HEADER $([IO.Path]::GetFileName($n)): linker version (major minor) and preferred ImageBase = $v"
}

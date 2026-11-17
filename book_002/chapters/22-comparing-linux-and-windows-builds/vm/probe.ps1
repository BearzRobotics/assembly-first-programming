# probe.ps1 - Chapter 22: what CreateFileA says about a missing file and about a directory (run on Windows by run22.cmd)
Add-Type -MemberDefinition '[DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Ansi)] public static extern IntPtr CreateFileA(string f, uint a, uint s, IntPtr sa, uint d, uint fl, IntPtr t);' -Name K -Namespace W
$read = [uint32]2147483648
$cases = @(@('nosuch', 128), @('samples', 128), @('samples', (128 -bor 33554432)))
foreach ($c in $cases) {
    $h = [W.K]::CreateFileA($c[0], $read, 1, [IntPtr]::Zero, 3, [uint32]$c[1], [IntPtr]::Zero)
    $ok = if ($h -eq [IntPtr](-1)) { 'INVALID_HANDLE_VALUE' } else { 'a handle' }
    '{0} flags=0x{1:x}: {2}, GetLastError={3}' -f $c[0], $c[1], $ok, [Runtime.InteropServices.Marshal]::GetLastWin32Error()
}

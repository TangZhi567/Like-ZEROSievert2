# Reads what is inside a Godot 4 pack (.pck, or an .exe with the pack inside), without Godot.
#   . .\tools\pack\pck.ps1; Get-PckFiles build\GREYPINE_win64\GREYPINE.pck
# One object per file: path, size, offset, md5 (as written in the pack). -Verify also reads every file and checks its md5.
function Get-PckFiles {
    param([Parameter(Mandatory)][string]$Path, [switch]$Verify)
    $fs = [IO.File]::Open((Resolve-Path $Path).ProviderPath, "Open", "Read", "Read")
    $br = New-Object IO.BinaryReader $fs
    $md = [Security.Cryptography.MD5]::Create()
    try {
        $magic = 0x43504447                      # "GDPC"
        $start = 0L
        if ($br.ReadUInt32() -ne $magic) {       # inside an .exe: the last 12 bytes are its length and the magic again
            $fs.Position = $fs.Length - 4
            if ($br.ReadUInt32() -ne $magic) { throw "no Godot pack in $Path" }
            $fs.Position = $fs.Length - 12
            $len = $br.ReadInt64()
            $start = $fs.Length - 12 - $len
            $fs.Position = $start
            if ($br.ReadUInt32() -ne $magic) { throw "no Godot pack in $Path" }
        }
        $format = $br.ReadUInt32()
        $engine = "{0}.{1}.{2}" -f $br.ReadUInt32(), $br.ReadUInt32(), $br.ReadUInt32()
        if ($format -lt 2 -or $format -gt 3) { throw "pack format $format is unknown to this script (Godot $engine)" }
        $flags = $br.ReadUInt32()
        if ($flags -band 1) { throw "the directory of the pack is encrypted" }
        $base = $br.ReadInt64()
        if ($flags -band 2) { $base += $start }
        if ($format -ge 3) { $fs.Position = $start + $br.ReadInt64() } else { $fs.Position += 64 }
        $count = $br.ReadUInt32()
        $list = New-Object Collections.Generic.List[object]
        for ($i = 0; $i -lt $count; $i++) {
            $n = $br.ReadUInt32()
            $name = [Text.Encoding]::UTF8.GetString($br.ReadBytes($n)).TrimEnd([char]0)
            $off = $br.ReadInt64(); $size = $br.ReadInt64()
            $sum = [BitConverter]::ToString($br.ReadBytes(16)).Replace("-", "").ToLower()
            $fl = $br.ReadUInt32()
            $list.Add([pscustomobject]@{ path = ($name -replace '^res://', ''); size = $size; offset = $base + $off; md5 = $sum; flags = $fl; ok = $null; engine = $engine })
        }
        if ($Verify) {
            foreach ($f in $list) {
                $fs.Position = $f.offset
                $data = $br.ReadBytes([int]$f.size)
                $f.ok = $data.Length -eq $f.size -and [BitConverter]::ToString($md.ComputeHash($data)).Replace("-", "").ToLower() -eq $f.md5
            }
        }
        return $list.ToArray()
    } finally { $md.Dispose(); $br.Dispose(); $fs.Dispose() }
}

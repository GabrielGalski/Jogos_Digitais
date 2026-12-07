param(
    [string]$Ffmpeg = 'ffmpeg',
    [string[]]$Only = @()
)

$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$masters = Join-Path $project 'output/card_showcase/master'
$destination = Join-Path $project 'assets/cards/showcase'
$posterFrames = @{
    M01=33; M02=39; M04=70; M05=34; M06=35; M07=39; M08=65; M09=47; M10=34; M11=64
    I01=47; I02=48; I03=46; I04=242; I05=97; I06=45; I07=112; I08=64; I09=46; I10=164
    I11=37; I12=75; I13=96
    U01=47; U02=68; U03=51; U04=37; U05=20; U06=49; U07=70; U08=121; U09=67; U10=177
    U11=58; U12=43; U13=51
}
$clips = [ordered]@{}
foreach ($id in ($posterFrames.Keys | Sort-Object)) {
    $clips[$id] = [ordered]@{
        video = "res://assets/cards/showcase/$id/clip.ogv"
        poster = "res://assets/cards/showcase/$id/poster.png"
    }
    if ($Only.Count -gt 0 -and $id -notin $Only) { continue }
    $source = Join-Path $masters $id
    $folder = Join-Path $destination $id
    New-Item -ItemType Directory -Force -Path $folder | Out-Null
    $inputs = @('-framerate', '60', '-i', (Join-Path $source '%04d.png'))
    $filter = @('-vf', 'fps=30')
    $secondTake = if ($id -eq 'U06') { 'U06_letal' } elseif ($id -eq 'I11') { 'I11_feixe' }
    if ($secondTake) {
        $inputs += @('-framerate', '60', '-i', (Join-Path $masters "$secondTake/%04d.png"))
        $filter = @('-filter_complex',
            '[0:v]trim=end=2.6,setpts=PTS-STARTPTS[a];[1:v]trim=end=2.6,setpts=PTS-STARTPTS[b];[a][b]concat=n=2:v=1:a=0,fps=30')
    }
    $output = Join-Path $folder 'clip.ogv'
    & $Ffmpeg -hide_banner -loglevel error -y @inputs @filter -an -c:v libtheora -g 1 -q:v 9 -pix_fmt yuv420p $output
    if ($LASTEXITCODE -ne 0) { throw "Falha ao codificar $id." }
    Copy-Item -LiteralPath (Join-Path $source ('{0:0000}.png' -f $posterFrames[$id])) -Destination (Join-Path $folder 'poster.png')
    Write-Output "$id $((Get-Item -LiteralPath $output).Length) bytes"
}
if ($Only.Count -eq 0) {
    $index = [ordered]@{ version = 2; width = 480; height = 480; fps = 30; cards = $clips }
    $index | ConvertTo-Json -Depth 5 | Set-Content -Encoding utf8 (Join-Path $destination 'index.json')
}

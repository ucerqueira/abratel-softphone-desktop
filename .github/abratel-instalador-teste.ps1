# Teste do instalador no CI: atualizar instalando POR CIMA da versao anterior, com o app aberto.
#
#   1. instala a versao publicada (a anterior), em silencio, e abre o app com a conta de teste que o teste de fumaca
#      deixou (linphonerc, atalhos e contatos ja existem no perfil do usuario);
#   2. roda o instalador novo em silencio (/S) com o app ABERTO: ele tem de fechar o app sozinho, tirar a versao
#      anterior, instalar e abrir o app de novo, sem perguntar nada;
#   3. roda o instalador novo outra vez, agora com as telas, de novo com o app aberto: foto de cada pagina; nao pode
#      aparecer pergunta ("feche o app", "desinstale a versao anterior").
# Em cada etapa confere a versao do exe instalado, a conta, os atalhos e (depois da atualizacao) o Opus religado.
# As linhas "OK" / "FALHOU" vao para shots\conferencia.txt; nao e usado no produto.
param(
  [string]$NovoInstalador,
  [string]$VersaoNova,
  [string]$UrlAnterior = 'https://github.com/ucerqueira/abratel-softphone-download/releases/download/windows/abratel-phone-windows.exe'
)
$ErrorActionPreference = 'Continue'
New-Item -ItemType Directory -Force shots | Out-Null
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public class WI {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint x, uint y, uint d, UIntPtr e);
}
"@
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$AE = [System.Windows.Automation.AutomationElement]

function Check($ok, $texto) {
  $linha = "$(if ($ok) { 'OK     ' } else { 'FALHOU ' }) instalador: $texto"
  Write-Host $linha
  Add-Content -Path shots\conferencia.txt -Value $linha -Encoding UTF8
}
function Shot($name, $handle) {
  $b = [System.Windows.Forms.SystemInformation]::VirtualScreen
  $x = $b.Left; $y = $b.Top; $w = $b.Width; $h = $b.Height
  $r = New-Object WI+RECT
  if ($handle -and $handle -ne [IntPtr]::Zero -and [WI]::GetWindowRect($handle, [ref]$r) -and ($r.R - $r.L) -gt 40) {
    $x = [Math]::Max($b.Left, $r.L - 12); $y = [Math]::Max($b.Top, $r.T - 12)
    $w = [Math]::Min($b.Width - $x, $r.R - $r.L + 24); $h = [Math]::Min($b.Height - $y, $r.B - $r.T + 24)
  }
  $bmp = New-Object System.Drawing.Bitmap $w, $h
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($x, $y, 0, 0, $bmp.Size)
  $bmp.Save((Join-Path (Resolve-Path shots) "$name.png"))
  $g.Dispose(); $bmp.Dispose()
}
function Click($x, $y) { [WI]::SetCursorPos($x, $y) | Out-Null; Start-Sleep -Milliseconds 300; [WI]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero); [WI]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero) }
function InstaladoExe {
  Get-ChildItem 'C:\Program Files', 'C:\Program Files (x86)' -Filter abratel-softphone.exe -Recurse -Depth 3 -ErrorAction SilentlyContinue | Select-Object -First 1
}
function VersaoInstalada {
  $e = InstaladoExe
  if ($e) { return "$($e.VersionInfo.FileVersion)".Trim() }
  return ''
}
function AppRodando { Get-Process abratel-softphone -ErrorAction SilentlyContinue | Select-Object -First 1 }
function FotoDoApp($name) {
  $p = AppRodando
  if ($p) { $p.Refresh(); Shot $name $p.MainWindowHandle } else { Shot $name $null }
}
# atalhos / contatos do usuario: ficam no registro (QSettings do app), categoria "abratel"
function Atalhos {
  $k = Get-ChildItem HKCU:\Software -Recurse -Depth 3 -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -eq 'abratel' } | Select-Object -First 1
  if (-not $k) { return '' }
  $v = Get-ItemProperty -Path $k.PSPath -ErrorAction SilentlyContinue
  return "atalhos=$($v.shortcuts) | contatos=$($v.ownContacts)"
}
function Conta($rcPath) { (Select-String -Path $rcPath -Pattern '^reg_identity=' -ErrorAction SilentlyContinue | ForEach-Object { $_.Line }) -join ' | ' }
function OpusLigado($rcPath) {
  # secao [audio_codec_N] com mime=opus: devolve o valor de enabled
  $sec = ''; $mime = @{}; $en = @{}
  foreach ($l in (Get-Content $rcPath -ErrorAction SilentlyContinue)) {
    if ($l -match '^\[(.+)\]$') { $sec = $Matches[1] }
    elseif ($sec -like 'audio_codec_*' -and $l -match '^mime=(.+)$') { $mime[$sec] = $Matches[1] }
    elseif ($sec -like 'audio_codec_*' -and $l -match '^enabled=(.+)$') { $en[$sec] = $Matches[1] }
  }
  $lista = @()
  foreach ($s in ($mime.Keys | Sort-Object { [int]($_ -replace '\D', '') })) { $lista += "$($mime[$s])=$($en[$s])" }
  return ($lista -join ' ')
}
function UltimaLinhaDoLog($padrao) {
  $l = Get-ChildItem "$env:LOCALAPPDATA\abratel-softphone" -Recurse -Filter *.log -ErrorAction SilentlyContinue | Sort-Object LastWriteTime |
       ForEach-Object { Select-String -Path $_.FullName -Pattern $padrao -ErrorAction SilentlyContinue } | Select-Object -Last 1
  if ($l) { return $l.Line }
  return ''
}
function SobrouInstalador {
  Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match '^(AbratelPhone|abratel-phone|Uninstall|Un_[A-Z]|Au_)' } | ForEach-Object { "$($_.ProcessName)($($_.Id))" }
}

"=== instalador: atualizar por cima da versao anterior ==="
Get-Process abratel-softphone -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep 2
$rc = "$env:LOCALAPPDATA\abratel-softphone\linphonerc"
if (-not (Test-Path $rc)) { Check $false "nao ha linphonerc do teste de fumaca em $rc (o teste de fumaca nao rodou?)"; exit 0 }
if (-not $NovoInstalador -or -not (Test-Path $NovoInstalador)) { Check $false "instalador novo nao encontrado ($NovoInstalador)"; exit 0 }

# 1) versao anterior (a publicada)
$antigo = Join-Path $env:RUNNER_TEMP 'abratel-phone-anterior.exe'
try { Invoke-WebRequest -Uri $UrlAnterior -OutFile $antigo -UseBasicParsing } catch { "download falhou: $_" }
if (-not (Test-Path $antigo) -or (Get-Item $antigo).Length -lt 10MB) { Check $false "nao baixou a versao anterior de $UrlAnterior"; exit 0 }
"versao anterior baixada: {0:N1} MB, versao do arquivo {1}" -f ((Get-Item $antigo).Length / 1MB), (Get-Item $antigo).VersionInfo.FileVersion
$i = Start-Process $antigo -ArgumentList '/S' -PassThru
if (-not $i.WaitForExit(300000)) { Shot 'A0-instalador-anterior-travado' $null; Stop-Process -Id $i.Id -Force; Check $false 'o instalador da versao anterior nao terminou em 5 min'; exit 0 }
Start-Sleep 3
$exe = InstaladoExe
$vAntiga = VersaoInstalada
"versao anterior instalada em: $($exe.FullName)  versao=$vAntiga"
Check ($exe -and $vAntiga -and $vAntiga -ne $VersaoNova) "versao anterior instalada ($vAntiga) e diferente da nova ($VersaoNova)"
if (-not $exe) { exit 0 }

# o linphonerc volta a ser "de versao anterior": sem a marca da migracao dos codecs (a versao anterior desliga o Opus ao abrir)
(Get-Content $rc) | Where-Object { $_ -notmatch '^abratel_codecs_rev=' } | Set-Content $rc -Encoding ASCII
$srv = Start-Process python -ArgumentList '.github\abratel-sip-fake.py' -PassThru -NoNewWindow -RedirectStandardOutput 'shots\sip-fake-instalador.log' -RedirectStandardError 'shots\sip-fake-instalador.err.log'
Start-Process $exe.FullName | Out-Null
Start-Sleep 40
FotoDoApp 'A1-versao-anterior-aberta'
$contaAntes = Conta $rc
$atalhosAntes = Atalhos
"antes: conta: $contaAntes"
"antes: $atalhosAntes"
"antes: codecs no linphonerc: $(OpusLigado $rc)"
Check ([bool](AppRodando)) "versao anterior ($vAntiga) aberta, com a conta de teste"

# 2) instalador novo, em silencio, com o app aberto
"--- instalador novo em silencio (/S), app aberto"
$t0 = Get-Date
$i = Start-Process $NovoInstalador -ArgumentList '/S' -PassThru
$terminou = $i.WaitForExit(360000)
if (-not $terminou) { Shot 'A2-instalador-silencioso-travado' $null; Stop-Process -Id $i.Id -Force -ErrorAction SilentlyContinue }
Check $terminou ("instalador silencioso terminou sozinho, sem pergunta, em {0:N0} s (codigo de saida {1})" -f ((Get-Date) - $t0).TotalSeconds, $i.ExitCode)
Start-Sleep 40
$v = VersaoInstalada
Check ($v -eq $VersaoNova) "depois do instalador silencioso o exe instalado e $v (esperado $VersaoNova)"
$app = AppRodando
Check ([bool]$app) "o app foi aberto de novo pelo instalador (estava aberto antes): $(if ($app) { $app.Path })"
FotoDoApp 'A2-depois-do-instalador-silencioso'
Check ((Conta $rc) -eq $contaAntes -and $contaAntes.Length -gt 0) "conta mantida: $(Conta $rc)"
Check ((Atalhos) -eq $atalhosAntes -and $atalhosAntes.Length -gt 0) "atalhos e contatos do usuario mantidos: $(Atalhos)"
$cod = OpusLigado $rc
"depois: codecs no linphonerc: $cod"
Check ($cod -match '(?i)opus=1') "Opus religado na atualizacao a partir da versao anterior (linphonerc: $cod)"
"log do app: $(UltimaLinhaDoLog 'Abratel: audio codecs set once')"
"log do app: $(UltimaLinhaDoLog 'Abratel: audio codecs offered')"
$sobra = SobrouInstalador
Check (-not $sobra) "nenhum instalador / desinstalador ficou aberto esperando resposta $sobra"

# 3) instalador novo COM as telas, de novo com o app aberto (agora por cima da propria versao nova)
"--- instalador novo com as telas, app aberto"
if (-not (AppRodando)) { Start-Process (InstaladoExe).FullName | Out-Null; Start-Sleep 30 }
$i = Start-Process $NovoInstalador -PassThru
$pagina = 0; $ultimo = ''; $perguntas = @(); $inicio = Get-Date; $semBotao = 0
$avancar = 'Next >', 'I Agree', 'Install', 'Finish', 'Avançar >', 'Concordo', 'Instalar', 'Concluir', 'Terminar'
$pergunta = 'OK', 'Yes', 'No', 'Retry', 'Sim', 'Não', 'Repetir'
while (-not $i.HasExited -and ((Get-Date) - $inicio).TotalSeconds -lt 420) {
  Start-Sleep 2
  $achou = $null; $janela = $null; $ehPergunta = $false; $textos = @()
  try {
    $cp = New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty, $i.Id)
    foreach ($t in $AE::RootElement.FindAll([System.Windows.Automation.TreeScope]::Children, $cp)) {
      $bs = $t.FindAll([System.Windows.Automation.TreeScope]::Descendants, (New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::Button)))
      $nomes = @($bs | ForEach-Object { $_.Current.Name })
      $temAvancar = @($nomes | Where-Object { $avancar -contains $_ }).Count -gt 0
      foreach ($b in $bs) {
        if (-not $b.Current.IsEnabled) { continue }
        if ($avancar -contains $b.Current.Name) { $achou = $b; $janela = $t; break }
        if (-not $temAvancar -and $pergunta -contains $b.Current.Name) { $achou = $b; $janela = $t; $ehPergunta = $true; break }
      }
      if ($achou) {
        $textos = @($janela.FindAll([System.Windows.Automation.TreeScope]::Descendants, (New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::Text))) | ForEach-Object { $_.Current.Name } | Where-Object { $_ } | Select-Object -First 3)
        break
      }
    }
  } catch { "UIA: $_" }
  if (-not $achou) { $semBotao++; continue }
  $titulo = $janela.Current.Name
  $chave = "$titulo|$($achou.Current.Name)|$($textos -join '|')"
  if ($chave -eq $ultimo) { continue }   # a mesma pagina ainda (o clique esta fazendo efeito)
  $ultimo = $chave
  $pagina++
  $hwnd = [IntPtr]$janela.Current.NativeWindowHandle
  [WI]::SetForegroundWindow($hwnd) | Out-Null; Start-Sleep 1
  $rotulo = ($achou.Current.Name -replace '[^A-Za-z]', '')
  if ($ehPergunta) {
    $perguntas += "${titulo}: $($textos -join ' / ') [$($achou.Current.Name)]"
    Shot ("A3-instalador-{0:d2}-PERGUNTA-{1}" -f $pagina, $rotulo) $hwnd
  } else {
    Shot ("A3-instalador-{0:d2}-pagina-botao-{1}" -f $pagina, $rotulo) $hwnd
  }
  "instalador, tela ${pagina}: '$titulo' botao '$($achou.Current.Name)' textos: $($textos -join ' / ')"
  $r = $achou.Current.BoundingRectangle
  Click ([int]($r.X + $r.Width / 2)) ([int]($r.Y + $r.Height / 2))
}
$terminou = $i.HasExited
if (-not $terminou) { Shot 'A3-instalador-com-telas-travado' $null; Stop-Process -Id $i.Id -Force -ErrorAction SilentlyContinue }
Check $terminou ("instalador com telas chegou ao fim em {0:N0} s, $pagina tela(s)" -f ((Get-Date) - $inicio).TotalSeconds)
Check ($perguntas.Count -eq 0) "nenhuma pergunta de 'feche o app' / 'desinstale a versao anterior' $(if ($perguntas.Count) { ': ' + ($perguntas -join ' || ') })"
Start-Sleep 40
$v = VersaoInstalada
Check ($v -eq $VersaoNova) "depois do instalador com telas o exe instalado e $v (esperado $VersaoNova)"
$app = AppRodando
Check ([bool]$app) "o app esta aberto depois do instalador com telas (caixa 'executar' da ultima pagina): $(if ($app) { $app.Path })"
FotoDoApp 'A4-depois-do-instalador-com-telas'
Check ((Conta $rc) -eq $contaAntes) "conta mantida: $(Conta $rc)"
Check ((Atalhos) -eq $atalhosAntes) "atalhos e contatos do usuario mantidos"
Check ((OpusLigado $rc) -match '(?i)opus=1') "Opus continua ligado: $(OpusLigado $rc)"

Get-Process abratel-softphone -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Stop-Process -Id $srv.Id -Force -ErrorAction SilentlyContinue
"--- servidor de mentira durante o teste do instalador"
Get-Content shots\sip-fake-instalador.log -ErrorAction SilentlyContinue | Select-String 'REGISTER' | Select-Object -First 6 | ForEach-Object { $_.Line }
Get-ChildItem "$env:LOCALAPPDATA\abratel-softphone" -Recurse -Filter *.log -ErrorAction SilentlyContinue | Select-Object -First 3 | ForEach-Object { Copy-Item $_.FullName "shots\app-depois-do-instalador-$($_.Name)" -Force }
exit 0

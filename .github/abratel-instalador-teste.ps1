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
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int hgt, bool repaint);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, System.Text.StringBuilder s, int n);
  delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr p, EnumProc f, IntPtr l);
  public static string Text(IntPtr h) { var s = new System.Text.StringBuilder(512); GetWindowText(h, s, 512); return s.ToString(); }
  // texto de um campo de edicao (WM_GETTEXT) e estado de uma caixa de marcar (BM_GETCHECK)
  [DllImport("user32.dll", CharSet = CharSet.Unicode, EntryPoint = "SendMessageW")] static extern IntPtr SendMessageText(IntPtr h, uint msg, IntPtr w, System.Text.StringBuilder l);
  public static string EditText(IntPtr h) { var s = new System.Text.StringBuilder(512); SendMessageText(h, 0x000D, (IntPtr)512, s); return s.ToString(); }
  public static bool Checked(IntPtr h) { return SendMessage(h, 0x00F0, IntPtr.Zero, IntPtr.Zero) == (IntPtr)1; }
  public static string Class(IntPtr h) { var s = new System.Text.StringBuilder(256); GetClassName(h, s, 256); return s.ToString(); }
  // janelas de primeiro nivel, visiveis, de um processo
  public static IntPtr[] Tops(int pid) {
    var l = new System.Collections.Generic.List<IntPtr>();
    EnumWindows((h, p) => { uint w; GetWindowThreadProcessId(h, out w); if (w == (uint)pid && IsWindowVisible(h)) l.Add(h); return true; }, IntPtr.Zero);
    return l.ToArray();
  }
  // controles visiveis dentro de uma janela (todos os niveis)
  public static IntPtr[] Kids(IntPtr top) {
    var l = new System.Collections.Generic.List<IntPtr>();
    EnumChildWindows(top, (h, p) => { if (IsWindowVisible(h)) l.Add(h); return true; }, IntPtr.Zero);
    return l.ToArray();
  }
}
"@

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

# 68: o que uma instalacao antiga deixava: a pasta do Menu Iniciar com a versao no nome ("Abratel Phone 6.2.5.4") e esse
# nome lembrado no registro ("Start Menu Folder"), que a pagina "Start Menu" do instalador trazia preenchido
function PastasMenu {
  @("$env:ProgramData\Microsoft\Windows\Start Menu\Programs", "$env:APPDATA\Microsoft\Windows\Start Menu\Programs") |
    ForEach-Object { Get-ChildItem $_ -Directory -Filter 'Abratel Phone*' -ErrorAction SilentlyContinue } | ForEach-Object { $_.Name }
}
function AtalhoDesktop {
  @("$env:PUBLIC\Desktop\Abratel Phone.lnk", "$env:USERPROFILE\Desktop\Abratel Phone.lnk") | Where-Object { Test-Path $_ } | Select-Object -First 1
}
"Menu Iniciar com a versao anterior: $((PastasMenu) -join ' | ')"
$velha = "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Abratel Phone 6.2.5.4"
New-Item -ItemType Directory -Force $velha | Out-Null
Set-Content -Path (Join-Path $velha 'Abratel Phone.lnk') -Value 'atalho velho de teste'
foreach ($view in '/reg:32', '/reg:64') { & reg.exe add 'HKLM\SOFTWARE\Abratel\Abratel Phone' /v 'Start Menu Folder' /t REG_SZ /d 'Abratel Phone 6.2.5.4' /f $view | Out-Null }
"Menu Iniciar antes do instalador novo (com a pasta velha de teste): $((PastasMenu) -join ' | ')"
"atalho na Area de Trabalho antes: $(AtalhoDesktop)"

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
$pm = @(PastasMenu)
"Menu Iniciar depois do instalador silencioso: $($pm -join ' | ')"
Check (($pm -contains 'Abratel Phone') -and -not ($pm | Where-Object { $_ -match '^Abratel Phone \d' })) "Menu Iniciar (silencioso): so a pasta 'Abratel Phone', sem versao; pastas antigas com versao removidas ($($pm -join ' | '))"
"atalho na Area de Trabalho depois do instalador silencioso (atualizacao; antes nao havia): $(AtalhoDesktop)"
# a pagina "Start Menu" do instalador com telas nao pode trazer a pasta lembrada com versao
foreach ($view in '/reg:32', '/reg:64') { & reg.exe add 'HKLM\SOFTWARE\Abratel\Abratel Phone' /v 'Start Menu Folder' /t REG_SZ /d 'Abratel Phone 6.2.5.4' /f $view | Out-Null }

# 3) instalador novo COM as telas, de novo com o app aberto (agora por cima da propria versao nova)
"--- instalador novo com as telas, app aberto"
if (-not (AppRodando)) { Start-Process (InstaladoExe).FullName | Out-Null; Start-Sleep 30 }
# (o app fica "sempre visivel" por cima das outras janelas: minimizado, para as fotos mostrarem o instalador)
$app = AppRodando
if ($app) { $app.Refresh(); [WI]::ShowWindow($app.MainWindowHandle, 6) | Out-Null; Start-Sleep 1 }
$i = Start-Process $NovoInstalador -PassThru
$pagina = 0; $perguntas = @(); $inicio = Get-Date; $diag = 0; $semBotao = 0; $diag2 = 0
$pastaProposta = ''; $opDesktop = ''
$avancar = 'Next >', 'I Agree', 'Install', 'Finish'
$pergunta = 'OK', 'Yes', 'No', 'Retry', 'Abort', 'Ignore'
# as janelas do instalador sao controles comuns do Windows (NSIS): acha-se o botao pelo texto e clica-se com BM_CLICK
while (-not $i.HasExited -and ((Get-Date) - $inicio).TotalSeconds -lt 420) {
  Start-Sleep 2
  $achou = [IntPtr]::Zero; $janela = [IntPtr]::Zero; $ehPergunta = $false; $nome = ''; $textos = @()
  foreach ($t in [WI]::Tops($i.Id)) {
    $kids = [WI]::Kids($t)
    $botoes = @($kids | Where-Object { [WI]::Class($_) -eq 'Button' })
    $nomes = @($botoes | ForEach-Object { ([WI]::Text($_) -replace '&', '') })
    $temAvancar = @($nomes | Where-Object { $avancar -contains $_ }).Count -gt 0
    foreach ($b in $botoes) {
      $n = ([WI]::Text($b) -replace '&', '')
      if ($avancar -contains $n) { if ([WI]::IsWindowEnabled($b)) { $achou = $b; $janela = $t; $nome = $n }; break }
      if (-not $temAvancar -and $pergunta -contains $n) { $achou = $b; $janela = $t; $nome = $n; $ehPergunta = $true; break }
    }
    if ($achou -ne [IntPtr]::Zero) {
      # (68) pagina "Start Menu": o campo com a pasta proposta
      foreach ($ed in @($kids | Where-Object { [WI]::Class($_) -eq 'Edit' })) { $te = [WI]::EditText($ed); if ($te -match 'Abratel Phone') { $pastaProposta = $te } }
      # (68) ultima pagina: a opcao do atalho na Area de Trabalho (caixa de marcar)
      foreach ($bt in $botoes) { $tb = ([WI]::Text($bt) -replace '&', ''); if ($tb -match 'Desktop') { $opDesktop = "$tb [marcada=$([WI]::Checked($bt))]" } }
      $textos = @($kids | Where-Object { [WI]::Class($_) -match 'Static|RichEdit' } | ForEach-Object { ([WI]::Text($_) -replace '\s+', ' ').Trim() } | Where-Object { $_.Length -gt 3 } | Select-Object -First 3)
      break
    }
    if ($diag -lt 3 -and $nomes.Count -gt 0) { $diag++; "instalador (esperando): janela '$([WI]::Text($t))' botoes: $($nomes -join ' | ')" }
  }
  if ($achou -eq [IntPtr]::Zero) {
    $semBotao++
    if ($semBotao % 15 -eq 0 -and $diag2 -lt 6) {
      $diag2++
      foreach ($t in [WI]::Tops($i.Id)) {
        $d = @([WI]::Kids($t) | ForEach-Object { "$([WI]::Class($_)):'$(([WI]::Text($_) -replace '\s+', ' '))'" } | Select-Object -First 14)
        "instalador (sem botao ha $($semBotao * 2) s): janela '$([WI]::Text($t))' [$([WI]::Class($t))] -> $($d -join ' ; ')"
      }
      Shot ("A3-instalador-esperando-{0:d2}" -f $diag2) $null
    }
    continue
  }
  $semBotao = 0
  $pagina++
  [WI]::SetForegroundWindow($janela) | Out-Null; Start-Sleep 1
  $rotulo = ($nome -replace '[^A-Za-z]', '')
  $titulo = [WI]::Text($janela)
  if ($ehPergunta) {
    $perguntas += "${titulo}: $($textos -join ' / ') [$nome]"
    Shot ("A3-instalador-{0:d2}-PERGUNTA-{1}" -f $pagina, $rotulo) $janela
  } else {
    Shot ("A3-instalador-{0:d2}-pagina-botao-{1}" -f $pagina, $rotulo) $janela
  }
  "instalador, tela ${pagina}: '$titulo' botao '$nome' textos: $($textos -join ' / ')"
  # PostMessage (nao SendMessage): se o clique abrir uma caixa de pergunta, o SendMessage so voltaria quando ela fechasse
  # clique de verdade (mouse), como o usuario: na pagina "Start Menu" (plugin do NSIS) o BM_CLICK no "Install" nao avanca
  $rb = New-Object WI+RECT
  if ([WI]::GetWindowRect($achou, [ref]$rb) -and ($rb.R - $rb.L) -gt 10) { Click ([int](($rb.L + $rb.R) / 2)) ([int](($rb.T + $rb.B) / 2)) }
  else { [WI]::PostMessage($achou, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null }
  Start-Sleep 2
  if ($pagina -gt 12) { "instalador: telas demais, parando"; break }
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
# 68: Menu Iniciar sempre "Abratel Phone" (a pagina nao traz a pasta com versao lembrada) e atalho na Area de Trabalho
$pm = @(PastasMenu)
Check ($pastaProposta -eq 'Abratel Phone' -and ($pm -contains 'Abratel Phone') -and -not ($pm | Where-Object { $_ -match '^Abratel Phone \d' })) "Menu Iniciar: a pagina do instalador propoe 'Abratel Phone' (proposto: '$pastaProposta') e so essa pasta existe ($($pm -join ' | '))"
$lnk = AtalhoDesktop
Check ($opDesktop -match 'marcada=True' -and [bool]$lnk) "atalho na Area de Trabalho: opcao marcada por padrao na ultima pagina ($opDesktop) e atalho criado ($lnk)"

# 4) 65: link de ativacao proprio "abratelphone-config:" registrado pelo instalador (nao o "linphone-config:"): o Windows
#    abre o exe instalado com o link, e o app que ja esta aberto recebe o link (instancia unica). Usa um endereco que
#    NAO e da Abratel: o app tem de recusar (nada e baixado).
$cmd = (Get-ItemProperty -Path 'Registry::HKEY_CLASSES_ROOT\abratelphone-config\shell\open\command' -ErrorAction SilentlyContinue).'(default)'
$proto = (Get-ItemProperty -Path 'Registry::HKEY_CLASSES_ROOT\abratelphone-config' -ErrorAction SilentlyContinue).'URL Protocol'
$lin = Test-Path 'Registry::HKEY_CLASSES_ROOT\linphone-config'
"registro: abratelphone-config -> $cmd (URL Protocol: '$proto'); linphone-config existe: $lin"
if (-not (AppRodando)) { Start-Process (InstaladoExe).FullName | Out-Null; Start-Sleep 30 }
$antes = @(Get-Process abratel-softphone -ErrorAction SilentlyContinue).Count
try { Start-Process 'abratelphone-config:https://example.invalid/app/sp/0123456789abcdef' } catch { "abrir o link falhou: $_" }
Start-Sleep 12
$recebido = UltimaLinhaDoLog 'Abratel: activation link received'
$recusado = UltimaLinhaDoLog 'Abratel: activation link refused'
$depois = @(Get-Process abratel-softphone -ErrorAction SilentlyContinue).Count
FotoDoApp 'A5-depois-do-link-abratelphone-config'
Check ($cmd -match 'abratel-softphone\.exe' -and $cmd -match '%1' -and $recebido -match 'example\.invalid' -and $recusado -match 'example\.invalid' -and $depois -eq $antes) "link abratelphone-config: registrado ($cmd), abre o app ja aberto (instancias $antes -> $depois), que recebe o link e recusa endereco fora da Abratel :: $recebido"

# 5) 68: ATIVACAO pelo link, de verdade (servidor de mentira: GET /app/sp/<token> entrega um XML com mais uma conta, e
#    cada token so uma vez). O app e aberto por este teste com ABRATEL_CI_ATIVACAO=1, que o deixa seguir um link para
#    http://127.0.0.1 (fora do teste so vale https://*.abratel.com.br).
function LogFake($padrao) { @(Select-String -Path shots\sip-fake-instalador.log -Pattern $padrao -ErrorAction SilentlyContinue | ForEach-Object { $_.Line }) }
function LinhasDoLog($padrao) {
  @(Get-ChildItem "$env:LOCALAPPDATA\abratel-softphone" -Recurse -Filter *.log -ErrorAction SilentlyContinue | Sort-Object LastWriteTime |
    ForEach-Object { Select-String -Path $_.FullName -Pattern $padrao -ErrorAction SilentlyContinue } | ForEach-Object { $_.Line })
}
Get-Process abratel-softphone -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep 3
$env:ABRATEL_CI_ATIVACAO = '1'
Start-Process (InstaladoExe).FullName | Out-Null
Start-Sleep 35
FotoDoApp 'A6-antes-da-ativacao'
# 5a) app ABERTO: o link chega pela segunda instancia e a ativacao acontece (antes: nada acontecia)
$antes = @(Get-Process abratel-softphone -ErrorAction SilentlyContinue).Count
try { Start-Process 'abratelphone-config:http://127.0.0.1:5067/app/sp/ci-aberto' } catch { "abrir o link falhou: $_" }
Start-Sleep 2; FotoDoApp 'A6a-ativando'
Start-Sleep 28
FotoDoApp 'A6b-depois-do-link-com-o-app-aberto'
$buscas = @(LogFake 'ATIVACAO GET /app/sp/ci-aberto ')
$reg = @(LogFake 'REGISTER de 931, expires=[1-9]')
$depois = @(Get-Process abratel-softphone -ErrorAction SilentlyContinue).Count
"ativacao (app aberto): $($buscas -join ' || ')"
"log do app: $((LinhasDoLog 'Abratel: activation') | Select-Object -Last 6 | ForEach-Object { $_ -replace '^.*(MESSAGE|WARNING) ', '' }) "
Check ($buscas.Count -eq 1 -and $buscas[0] -match '-> 200' -and $reg.Count -ge 1 -and $depois -eq $antes) "link de ativacao com o app aberto: baixado UMA vez ($($buscas.Count) busca(s)), conta nova registrada (REGISTER do 931: $($reg.Count)), sem segunda janela (instancias $antes -> $depois); contas: $(Conta $rc)"
# 5b) link ja usado (410): mensagem clara, nada de "http error"; o link morto nao fica guardado
try { Start-Process 'abratelphone-config:http://127.0.0.1:5067/app/sp/ci-usado' } catch { "abrir o link falhou: $_" }
Start-Sleep 6; FotoDoApp 'A7-link-ja-usado'
Start-Sleep 14
$b410 = @(LogFake 'ATIVACAO GET /app/sp/ci-usado ')
$msg = (LinhasDoLog 'Abratel: activation failed') | Select-Object -Last 1
$guardado = Select-String -Path $rc -Pattern '^config-uri=' -ErrorAction SilentlyContinue
Check ($b410.Count -eq 1 -and $b410[0] -match '-> 410' -and $msg -match 'http error' -and $msg -match '(foi usado ou venceu|already been used)' -and -not $guardado -and [bool](AppRodando)) "link de ativacao ja usado (410): buscado uma vez, o app mostra 'Este link ja foi usado ou venceu...' e esquece o link ($($msg -replace '^.*WARNING ', ''))"
# 5c) app FECHADO: o link abre o app e ativa, tambem com uma busca so
Get-Process abratel-softphone -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep 4
try { Start-Process 'abratelphone-config:http://127.0.0.1:5067/app/sp/ci-fechado' } catch { "abrir o link falhou: $_" }
Start-Sleep 50
FotoDoApp 'A8-depois-do-link-com-o-app-fechado'
$buscasF = @(LogFake 'ATIVACAO GET /app/sp/ci-fechado ')
$regF = @(LogFake 'REGISTER de 932, expires=[1-9]')
"ativacao (app fechado): $($buscasF -join ' || ')"
Check ($buscasF.Count -eq 1 -and $buscasF[0] -match '-> 200' -and $regF.Count -ge 1 -and @(Get-Process abratel-softphone -ErrorAction SilentlyContinue).Count -eq 1) "link de ativacao com o app fechado: abre o app, baixado UMA vez ($($buscasF.Count) busca(s)) e a conta nova registra (REGISTER do 932: $($regF.Count)); contas: $(Conta $rc)"
$aa = Select-String -Path $rc -Pattern '^auto_answer=1' -ErrorAction SilentlyContinue
Check (-not $aa) "atender sozinho continua desligado depois de instalar, atualizar e ativar duas contas (auto_answer=1 no linphonerc: $([bool]$aa))"
$total = @(LogFake 'ATIVACAO GET ')
"todas as buscas de ativacao no servidor: $($total.Count)"
$total | ForEach-Object { "   $_" }

Get-Process abratel-softphone -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Stop-Process -Id $srv.Id -Force -ErrorAction SilentlyContinue
"--- servidor de mentira durante o teste do instalador"
Get-Content shots\sip-fake-instalador.log -ErrorAction SilentlyContinue | Select-String 'REGISTER' | Select-Object -First 6 | ForEach-Object { $_.Line }
Get-ChildItem "$env:LOCALAPPDATA\abratel-softphone" -Recurse -Filter *.log -ErrorAction SilentlyContinue | Select-Object -First 3 | ForEach-Object { Copy-Item $_.FullName "shots\app-depois-do-instalador-$($_.Name)" -Force }
exit 0

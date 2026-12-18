# Gl1tchDash: talks to your local Ollama model ("Ada").
#   -Mode ask      answers the question saved in data\ask.ini  -> data\answer.txt
#   -Mode explain  explains the top security headline          -> data\explain.txt
# Nothing leaves your computer: requests only go to $OllamaUrl (localhost by default).

param(
    [ValidateSet('ask', 'explain')][string]$Mode = 'ask',
    [string]$DataDir = (Join-Path $PSScriptRoot '..\data'),
    [string]$Model = 'qwen3:8b',
    [string]$OllamaUrl = 'http://localhost:11434'
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path $DataDir)) { New-Item -ItemType Directory -Path $DataDir | Out-Null }

function Write-Utf8([string]$Path, [string]$Text) {
    $tmp = "$Path.tmp"
    [IO.File]::WriteAllText($tmp, $Text, (New-Object Text.UTF8Encoding $false))
    Move-Item -Path $tmp -Destination $Path -Force
}
function Read-Key([string]$Path, [string]$Key) {
    if (-not (Test-Path $Path)) { return '' }
    foreach ($line in [IO.File]::ReadAllLines($Path)) {
        if ($line.StartsWith("$Key=")) { return $line.Substring($Key.Length + 1) }
    }
    return ''
}

if ($Mode -eq 'ask') {
    $out = Join-Path $DataDir 'answer.txt'
    $q = (Read-Key (Join-Path $DataDir 'ask.ini') 'Q').Trim().Trim('"')
    if (-not $q) { Write-Utf8 $out 'Type a question first.'; exit }
    $system = 'You are Ada, an assistant in a small desktop widget used by a developer interested in security. ' +
              'The answer box fits about 200 characters, so: give the answer itself in the first words, then at most one short sentence of useful detail. Give a command only when the question asks how to do something (never for "what is" or "who" questions); write it once, as: Run <command> to <what it does>. No backticks. ' +
              'No preamble ("Sure", "Great question"), no markdown, no lists. If you do not know or it depends on facts you lack, say so in a few words rather than guessing. ' +
              "Today is $((Get-Date).ToString('dddd d MMMM yyyy, h:mm tt', [Globalization.CultureInfo]::InvariantCulture))."
    $prompt = $q
    $limit = 90
    $maxLen = 220
    $json = $false
} else {
    $out = Join-Path $DataDir 'explain.txt'
    $headline = Read-Key (Join-Path $DataDir 'state.txt') 'n1_title'
    if (-not $headline) { Write-Utf8 $out 'No headline to explain yet.'; exit }
    $system = 'You explain a security headline to a developer in plain English, in at most 190 characters total. ' +
              'Reply as JSON with two fields. "what": one sentence under 100 characters, what is happening and who is affected, in everyday words. ' +
              '"do": one sentence under 80 characters starting with a verb, one concrete thing the reader should check or do, for example "Never paste commands from web pages into Run or PowerShell." ' +
              'You only have the headline: do not invent CVE numbers, versions or names that are not in it, and do not define a term you are unsure of. No preamble, no markdown. ' +
              'Terms that often appear: ClickFix = fake error or CAPTCHA pages that trick people into pasting a command into Run or PowerShell; ' +
              'RCE = an attacker can run code remotely; zero-day = exploited before a fix exists; actively exploited = attacks are happening now; ' +
              'supply-chain attack = malicious code slipped into a trusted package or update; infostealer = malware that steals saved passwords and cookies; ' +
              'worming = spreads to other machines on its own; backdoor or RAT = gives attackers remote control.'
    $prompt = "Headline: $headline"
    $limit = 110
    $maxLen = 200
    $json = $true
}

try {
    $body = @{
        model   = $Model
        system  = $system
        prompt  = $prompt
        stream  = $false
        options = @{ num_predict = $limit; temperature = 0.3 }
    }
    if ($json) { $body.format = 'json' }
    if ($Model -match '(?i)qwen3|deepseek-r1|gpt-oss|magistral') { $body.think = $false }   # thinking models: answer directly
    $body = $body | ConvertTo-Json -Depth 4
    $res = Invoke-RestMethod -Method Post -Uri "$OllamaUrl/api/generate" `
        -Body ([Text.Encoding]::UTF8.GetBytes($body)) -ContentType 'application/json; charset=utf-8' -TimeoutSec 170
    $raw = [string]$res.response
    if ($json) {
        # Explain: join the two parts; if the JSON is broken, fall back to the raw text.
        # Trim "what" on its own so the "do" sentence always fits in the box.
        try {
            $o = $raw | ConvertFrom-Json
            # Shorten a sentence by cutting before a clause ("that ...", "via ...", ", ..."), so it still reads whole.
            function Fit([string]$s, [int]$n) {
                $s = ($s -replace '\s+', ' ').Trim().TrimEnd('.')
                if ($s.Length -le $n) { return $s }
                $cut = $s.Substring(0, $n); $c = -1
                foreach ($m in [regex]::Matches($cut, ',\s| (that|which|who|by|after|to|and|tricking|using|through|via|with|in|on|for|from) ')) { if ($m.Index -ge 35) { $c = $m.Index } }
                if ($c -ge 35) { return $cut.Substring(0, $c) }
                return $cut.Substring(0, $cut.LastIndexOf(' ')).TrimEnd(',', ';') + '…'
            }
            $do = Fit ([string]$o.do) 90
            $what = Fit ([string]$o.what) ($maxLen - $do.Length - 3)
            $raw = ((@($what, $do) | Where-Object { $_ }) -join '. ') -replace '…\.', '…'
            if ($raw) { $raw += '.' }
        } catch { }
    }
    $raw = $raw -replace '(?s)<think>.*?</think>', '' -replace '`', ''
    $text = ($raw -replace '[\r\n]+', ' ' -replace '\*\*?', '' -replace '\s{2,}', ' ').Trim()
    $text = ($text -replace '^(?i)(Ada:|Answer:|Sure[,!.]?|Certainly[,!.]?)\s*', '').Trim('"', ' ')
    # The model sometimes tacks a command onto "what is" answers: keep commands only for how-to questions.
    if ($Mode -eq 'ask' -and $q -notmatch '(?i)\b(how|command|cmd|powershell|terminal|run|check|find|list|show|see|get|install|enable|disable|fix)\b') {
        $text = ($text -replace '(?<=[.!?])\s+Run\s.*$', '').Trim()
    }
    # Fit the box: keep whole sentences that fit, otherwise cut at a word.
    if ($text.Length -gt $maxLen) {
        $cut = $text.Substring(0, $maxLen)
        $end = [math]::Max($cut.LastIndexOf('. '), [math]::Max($cut.LastIndexOf('? '), $cut.LastIndexOf('! ')))
        if ($cut.EndsWith('.') -or $cut.EndsWith('?') -or $cut.EndsWith('!')) { $text = $cut }
        elseif ($end -ge 60) { $text = $cut.Substring(0, $end + 1) }
        else { $text = $cut.Substring(0, [math]::Max(1, $cut.LastIndexOf(' '))).TrimEnd(',', ';', ' ') + '…' }
    }
    if (-not $text) { $text = 'Ada returned an empty answer. Try again.' }
    Write-Utf8 $out $text
} catch {
    $msg = $_.Exception.Message
    if ($msg -match '(?i)not found|404') {
        Write-Utf8 $out "Model '$Model' isn't installed. Run: ollama pull $Model"
    } elseif ($msg -match '(?i)timed out|timeout') {
        Write-Utf8 $out 'Ada took too long to answer (the model may still be loading). Try again.'
    } else {
        Write-Utf8 $out "Can't reach Ollama at $OllamaUrl. Is it running? (ollama serve)"
    }
}

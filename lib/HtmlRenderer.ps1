function Render-RealDeletionsHtml {
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()][object[]]$Files = @(),
        [string]$Title = 'Git Real Deletions',
        [string]$Subtitle = '',
        [string[]]$ExcludedPaths = @()
    )

    $totalDel = 0; $totalMod = 0; $totalAdd = 0; $totalMovOld = 0; $totalMovNew = 0; $totalDup = 0; $pureMove = 0
    foreach ($f in $Files) {
        if ($f.onlyMoved) { $pureMove++ }
        $totalDel += $f.realRemoved
        $totalMod += [int]$f.modifiedCount
        $totalAdd += $f.realAdded
        $totalMovOld += $f.movedOld
        $totalMovNew += $f.movedNew
        $totalDup += $f.duplicateRemoved
    }

    $enc = { param([string]$s) [System.Net.WebUtility]::HtmlEncode($s) }
    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.AppendLine('<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">')
    [void]$sb.AppendLine("<title>$(& $enc $Title)</title>")
    [void]$sb.AppendLine('<style>')
    [void]$sb.AppendLine(@'
:root{--bg:#0f1117;--surf:#161b22;--surf2:#1f2530;--bd:#2d333b;--fg:#e6edf3;--mut:#8b949e;--add-bg:rgba(46,160,67,.16);--add-fg:#7ee787;--del-bg:rgba(248,81,73,.16);--del-fg:#ffa198;--movo-bg:rgba(163,113,247,.14);--movo-fg:#d2a8ff;--movn-bg:rgba(56,189,248,.14);--movn-fg:#79c0ff;--dup-bg:rgba(210,153,34,.15);--dup-fg:#e3b341;--mod-bg:rgba(210,153,34,.08);--mod-fg:#c9d1d9;--acc:#58a6ff}
*{box-sizing:border-box}body{margin:0;padding:24px;background:var(--bg);color:var(--fg);font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;line-height:1.45}
.container{max-width:1200px;margin:0 auto}header,.toolbar{background:var(--surf);border:1px solid var(--bd);border-radius:10px;padding:14px 20px;margin-bottom:16px}
h1{margin:0 0 4px;font-size:1.25rem}.sub{color:var(--mut);font-size:.92rem;margin-bottom:12px}.notice{margin-bottom:12px;padding:7px 12px;border-radius:6px;border:1px solid var(--bd);background:var(--surf2);color:var(--mut);font-size:.86rem}.pills{display:flex;flex-wrap:wrap;gap:8px}
.pill{font-size:.84rem;padding:4px 10px;border-radius:999px;border:1px solid var(--bd);background:var(--surf2)}
.pill-del{color:var(--del-fg);border-color:rgba(248,81,73,.4)}.pill-mod{color:#e3b341;border-color:rgba(210,153,34,.4)}.pill-add{color:var(--add-fg);border-color:rgba(46,160,67,.4)}.pill-mov{color:var(--movn-fg);border-color:rgba(56,189,248,.35)}.pill-dup{color:var(--dup-fg);border-color:rgba(210,153,34,.4)}
.toolbar{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:12px;position:sticky;top:10px;z-index:10}
.toggles,.btns{display:flex;flex-wrap:wrap;gap:14px;align-items:center}.tlabel{display:flex;align-items:center;gap:6px;cursor:pointer;user-select:none;font-size:.9rem}
button{background:var(--surf2);color:var(--fg);border:1px solid var(--bd);border-radius:6px;padding:6px 12px;cursor:pointer;font-size:.84rem}button:hover{border-color:var(--acc)}
.file-card{background:var(--surf);border:1px solid var(--bd);border-radius:8px;margin-bottom:14px;overflow:hidden}
.file-card>summary{padding:10px 16px;background:var(--surf2);cursor:pointer;display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:10px;font-family:ui-monospace,SFMono-Regular,Consolas,monospace;font-size:.9rem}
.file-card>summary:hover{background:#262d3a}.badges{display:flex;flex-wrap:wrap;gap:6px;font-family:sans-serif;font-size:.78rem}
.badge{padding:2px 8px;border-radius:999px;background:#2b323d;color:var(--mut)}.b-del{color:var(--del-fg);background:var(--del-bg)}.b-mod{color:#e3b341;background:var(--dup-bg)}.b-add{color:var(--add-fg);background:var(--add-bg)}.b-mov{color:var(--movn-fg);background:var(--movn-bg)}.b-dup{color:var(--dup-fg);background:var(--dup-bg)}.b-delfile{color:#ff7b72;background:rgba(248,81,73,.22)}
.hunk{border-top:1px solid var(--bd)}.hunk-header{padding:4px 14px;background:#131820;color:var(--mut);font-family:ui-monospace,SFMono-Regular,Consolas,monospace;font-size:.8rem}
.diff-lines{font-family:ui-monospace,SFMono-Regular,Consolas,monospace;font-size:.84rem}
.diff-line{padding:1px 14px;white-space:pre-wrap;word-break:break-word}
.line-context{color:var(--mut)}.line-added{background:var(--add-bg);color:var(--add-fg)}.line-removed{background:var(--del-bg);color:var(--del-fg)}.line-moved-old{background:var(--movo-bg);color:var(--movo-fg)}.line-moved-new{background:var(--movn-bg);color:var(--movn-fg)}.line-duplicate{background:var(--dup-bg);color:var(--dup-fg)}.line-modified{background:var(--mod-bg);color:var(--mod-fg)}
.idiff-del{background:rgba(248,81,73,.28);color:var(--del-fg);text-decoration:line-through;border-radius:2px;padding:0 1px}.idiff-add{background:rgba(46,160,67,.28);color:var(--add-fg);text-decoration:none;border-radius:2px;padding:0 1px}.mod-meta{color:var(--mut);font-size:.76rem;margin-left:8px;user-select:none}
.empty{padding:36px;text-align:center;color:var(--mut);background:var(--surf);border:1px solid var(--bd);border-radius:10px}
body.hide-added .line-added,body.hide-moved .line-moved-old,body.hide-moved .line-moved-new,body.hide-duplicates .line-duplicate,body.hide-modified .line-modified,body.hide-context .line-context,body.hide-context .hunk-header{display:none}
'@)
    [void]$sb.AppendLine('</style></head><body class="hide-added hide-moved hide-context hide-duplicates"><div class="container"><header>')
    [void]$sb.AppendLine("<h1>$(& $enc $Title)</h1>")
    if ($Subtitle) { [void]$sb.AppendLine("<div class=""sub"">$(& $enc $Subtitle)</div>") }
    if ($ExcludedPaths -and $ExcludedPaths.Count -gt 0) {
        [void]$sb.AppendLine("<div class=""notice"">Excluded from this report: $(& $enc ($ExcludedPaths -join ', '))</div>")
    }
    [void]$sb.AppendLine('<div class="pills">')
    [void]$sb.AppendLine("<span class=""pill pill-del"">-$totalDel real deletions</span>")
    if ($totalMod -gt 0) { [void]$sb.AppendLine("<span class=""pill pill-mod"">~$totalMod modified / near-moved</span>") }
    [void]$sb.AppendLine("<span class=""pill pill-add"">+$totalAdd additions hidden</span>")
    [void]$sb.AppendLine("<span class=""pill pill-mov"">$totalMovOld / $totalMovNew moved lines hidden</span>")
    if ($totalDup -gt 0) { [void]$sb.AppendLine("<span class=""pill pill-dup"">$totalDup repo duplicates hidden</span>") }
    if ($pureMove -gt 0) { [void]$sb.AppendLine("<span class=""pill"">$pureMove pure move/rename files hidden</span>") }
    [void]$sb.AppendLine('</div></header><div class="toolbar"><div class="toggles">')
    [void]$sb.AppendLine('<label class="tlabel" title="Show slightly edited or near-moved lines with inline diff"><input type="checkbox" id="toggleModified" checked> Modified / near-moved</label>')
    [void]$sb.AppendLine('<label class="tlabel" title="Show added (+) lines"><input type="checkbox" id="toggleAdded"> Additions</label>')
    [void]$sb.AppendLine('<label class="tlabel" title="Show cross-file moved blocks and pure renames"><input type="checkbox" id="toggleMoved"> Moved lines &amp; renames</label>')
    [void]$sb.AppendLine('<label class="tlabel" title="Show deleted lines that still exist elsewhere in the repository"><input type="checkbox" id="toggleDuplicates"> Existing duplicates in repo</label>')
    [void]$sb.AppendLine('<label class="tlabel" title="Show unchanged context lines and hunk headers"><input type="checkbox" id="toggleContext"> Context &amp; hunk headers</label>')
    [void]$sb.AppendLine('</div><div class="btns"><button type="button" title="Expand all visible file cards" onclick="setAllOpen(true)">Expand all</button><button type="button" title="Collapse all file cards" onclick="setAllOpen(false)">Collapse all</button></div></div>')
    [void]$sb.AppendLine('<div id="emptyState" class="empty" hidden>No matching changes for the current filter settings.</div>')

    foreach ($f in $Files) {
        $hasDel = if ($f.realRemoved -gt 0) { '1' } else { '0' }
        $hasMod = if ([int]$f.modifiedCount -gt 0) { '1' } else { '0' }
        $hasAdd = if ($f.realAdded -gt 0) { '1' } else { '0' }
        $hasMov = if ($f.movedOld -gt 0 -or $f.movedNew -gt 0) { '1' } else { '0' }
        $hasDup = if ($f.duplicateRemoved -gt 0) { '1' } else { '0' }
        $isRen = if ($f.isRename) { '1' } else { '0' }
        $openAttr = if (($f.realRemoved -gt 0 -or [int]$f.modifiedCount -gt 0) -and -not $f.isDeleted) { ' open' } else { '' }
        $pathLabel = if ($f.isRename -and $f.oldPath -ne $f.newPath) { "$($f.oldPath) -> $($f.newPath)" } else { $f.newPath }

        [void]$sb.AppendLine("<details class=""file-card"" data-has-del=""$hasDel"" data-has-mod=""$hasMod"" data-has-add=""$hasAdd"" data-has-moved=""$hasMov"" data-has-dup=""$hasDup"" data-is-rename=""$isRen""$openAttr><summary>")
        [void]$sb.AppendLine("<span>$(& $enc $pathLabel)</span><span class=""badges"">")
        if ($f.isDeleted) { [void]$sb.AppendLine('<span class="badge b-delfile">Deleted</span>') }
        if ($f.onlyMoved) { [void]$sb.AppendLine('<span class="badge b-mov">Moved / Renamed only</span>') }
        if ($f.realRemoved -gt 0) { [void]$sb.AppendLine("<span class=""badge b-del"">-$($f.realRemoved)</span>") }
        if ([int]$f.modifiedCount -gt 0) { [void]$sb.AppendLine("<span class=""badge b-mod"">~$($f.modifiedCount) mod</span>") }
        if ($f.duplicateRemoved -gt 0) { [void]$sb.AppendLine("<span class=""badge b-dup"">Dup: -$($f.duplicateRemoved)</span>") }
        if ($f.realAdded -gt 0) { [void]$sb.AppendLine("<span class=""badge b-add"">+$($f.realAdded)</span>") }
        if ($f.movedOld -gt 0 -or $f.movedNew -gt 0) { [void]$sb.AppendLine("<span class=""badge b-mov"">Moves: -$($f.movedOld) / +$($f.movedNew)</span>") }
        [void]$sb.AppendLine('</span></summary>')

        foreach ($h in $f.hunks) {
            $hD = if ($h.hasDel) { '1' } else { '0' }
            $hMod = if ($h.hasMod) { '1' } else { '0' }
            $hA = if ($h.hasAdd) { '1' } else { '0' }
            $hM = if ($h.hasMoved) { '1' } else { '0' }
            $hU = if ($h.hasDup) { '1' } else { '0' }
            [void]$sb.AppendLine("<div class=""hunk"" data-has-del=""$hD"" data-has-mod=""$hMod"" data-has-add=""$hA"" data-has-moved=""$hM"" data-has-dup=""$hU"">")
            [void]$sb.AppendLine("<div class=""hunk-header"">$(& $enc $h.header)</div><div class=""diff-lines"">")
            foreach ($l in $h.lines) {
                if ($l.kind -eq 'modified' -and $l.inlineDiff) {
                    $inner = [System.Text.StringBuilder]::new('~ ')
                    foreach ($seg in $l.inlineDiff) {
                        $txt = & $enc $seg.text
                        if ($seg.op -eq 'del') { [void]$inner.Append("<del class=""idiff-del"">$txt</del>") }
                        elseif ($seg.op -eq 'add') { [void]$inner.Append("<ins class=""idiff-add"">$txt</ins>") }
                        else { [void]$inner.Append($txt) }
                    }
                    $pct = [int]([double]$l.similarity * 100)
                    $meta = if ($l.movedToPath) { "($pct% match &rarr; $(& $enc $l.movedToPath))" } else { "($pct% match)" }
                    [void]$sb.AppendLine("<div class=""diff-line line-modified"">$($inner.ToString())<span class=""mod-meta"">$meta</span></div>")
                } else {
                    $tAttr = if ($l.duplicateIn) { " title=""Still exists in: $(& $enc $l.duplicateIn)""" } else { '' }
                    [void]$sb.AppendLine("<div class=""diff-line line-$($l.kind)""$tAttr>$(& $enc $l.text)</div>")
                }
            }
            [void]$sb.AppendLine('</div></div>')
        }
        [void]$sb.AppendLine('</details>')
    }

    [void]$sb.AppendLine('</div><script>')
    [void]$sb.AppendLine(@'
const tMod=document.getElementById('toggleModified'),tAdd=document.getElementById('toggleAdded'),tMov=document.getElementById('toggleMoved'),tDup=document.getElementById('toggleDuplicates'),tCtx=document.getElementById('toggleContext'),emptyEl=document.getElementById('emptyState');
function updateVisibility(){
  const sMod=tMod.checked,sA=tAdd.checked,sM=tMov.checked,sD=tDup.checked,sC=tCtx.checked;
  document.body.classList.toggle('hide-modified',!sMod);document.body.classList.toggle('hide-added',!sA);document.body.classList.toggle('hide-moved',!sM);
  document.body.classList.toggle('hide-duplicates',!sD);document.body.classList.toggle('hide-context',!sC);
  document.querySelectorAll('.hunk').forEach(el=>{
    el.hidden=!(el.dataset.hasDel==='1'||(sMod&&el.dataset.hasMod==='1')||(sA&&el.dataset.hasAdd==='1')||(sM&&el.dataset.hasMoved==='1')||(sD&&el.dataset.hasDup==='1'));
  });
  let vis=0;
  document.querySelectorAll('.file-card').forEach(el=>{
    const v=el.dataset.hasDel==='1'||(sMod&&el.dataset.hasMod==='1')||(sA&&el.dataset.hasAdd==='1')||(sM&&(el.dataset.hasMoved==='1'||el.dataset.isRename==='1'))||(sD&&el.dataset.hasDup==='1');
    el.hidden=!v;if(v)vis++;
  });
  emptyEl.hidden=vis>0;
}
[tMod,tAdd,tMov,tDup,tCtx].forEach(el=>el.addEventListener('change',updateVisibility));
updateVisibility();
function setAllOpen(state){document.querySelectorAll('.file-card').forEach(el=>{el.open=state;});}
'@)
    [void]$sb.AppendLine('</script></body></html>')
    return $sb.ToString()
}

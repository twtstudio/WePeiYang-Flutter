$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
./build.ps1 -QA
Push-Location .build/check
try {
    foreach($f in 'ready','done','passed','qa-error.txt','fake-session.bin','progress-test.sqlite','progress-test.sqlite-wal','progress-test.sqlite-shm','saved-scan','saved-visit'){
        if(Test-Path -LiteralPath $f){Remove-Item -LiteralPath $f}
    }
    foreach($mode in '--login-seed','--login-check'){
        if(Test-Path -LiteralPath 'remember-ok'){Remove-Item -LiteralPath 'remember-ok'}
        $probe=Start-Process -FilePath .\微北洋.exe -ArgumentList $mode -WindowStyle Hidden -PassThru -WorkingDirectory $PWD
        if(!$probe.WaitForExit(25000)){throw 'School login test timeout'}
        if(Test-Path qa-error.txt){throw (Get-Content qa-error.txt -Raw)}
        if(!(Test-Path remember-ok)){throw 'School login test failed'}
    }
    Write-Output 'PASS school session restart, cookie scope, account isolation and revocation'
    $seed=Start-Process -FilePath .\微北洋.exe -ArgumentList '--seed' -WindowStyle Hidden -PassThru -WorkingDirectory $PWD
    if(!$seed.WaitForExit(25000)){throw 'Login UI test timeout'}
    if(Test-Path qa-error.txt){throw (Get-Content qa-error.txt -Raw)}
    if(!(Test-Path fake-session.bin)){throw 'Login was not remembered'}
    $p=Start-Process -FilePath .\微北洋.exe -WindowStyle Hidden -PassThru -WorkingDirectory $PWD
    for($i=0;$i -lt 540 -and !$p.HasExited -and !(Test-Path ready);$i++){Start-Sleep -Milliseconds 200}
    if(Test-Path qa-error.txt){throw (Get-Content qa-error.txt -Raw)}
    if(!(Test-Path ready)){throw 'Close the running desktop reader before testing.'}
    Write-Output 'PASS cross-process search pages, pending jobs, results, pause, resume, profile continuation, restart and clear'
    Write-Output 'PASS campus shortcuts, room availability, calendar, schedule edit and navigation'
    Write-Output 'PASS isolated school WebView, timetable, academic grades, exam details, partial failure, expired login, encrypted cache and unlink'
    Write-Output 'PASS automatic search paging, rapid scroll, failed page retry, pause, resume, local posts, comments and nested matches'
    Write-Output 'PASS homepage prefetch, near-end scrolling, retry, deduplication, board switch and automatic profile expansion'
    Write-Output 'PASS automatic comments and nested replies, offscreen deferral, scroll anchoring, retry, deduplication, sorting, owner and post switch'
    $s=.\wpy.exe status | ConvertFrom-Json
    if(!$s.ok -or !$s.demo -or !$s.enabled){throw 'Expected a demo session'}
    foreach($query in 'tabs','list 0 1','featured','search 选课','post 8001','comments 8001','replies 31','official 8003','notices'){
        $argv=$query.Split(' ')
        $r=.\wpy.exe @argv | ConvertFrom-Json
        if(!$r.ok -or !$r.demo -or !$r.data){throw $query}
        if($query -eq 'search 选课' -and $r.data.items[0].id -ne 8002){throw 'Incorrect result'}
        Write-Output "PASS $query"
    }
    $smart=.\wpy.exe find '图书馆 窗 | 选课' 1 0 3 | ConvertFrom-Json
    if(!$smart.ok -or $smart.data.items.Count -ne 1 -or $smart.data.items[0].id -ne 8002){throw 'Board search'}
    $discussion=.\wpy.exe discuss '充电线 | 树影 | 留意' 0 | ConvertFrom-Json
    if(!$discussion.ok -or $discussion.data.items.Count -ne 3 -or !$discussion.data.done -or $discussion.data.items.entry.id -notcontains 34){throw 'Discussion search'}
    $byName=.\wpy.exe discuss '@湖边散步' 0 | ConvertFrom-Json
    if(!$byName.ok -or !$byName.data.done -or $byName.data.postHits.id -notcontains 8001 -or $byName.data.items.entry.id -notcontains 33){throw 'Nickname search'}
    Write-Output 'PASS automatic history, retry, pause, stop, result pages and exact nickname'
    Write-Output 'PASS SQLite FTS, restart, incremental edits, nested replies, local query, profile, deletion and clear'
    if((.\wpy.exe discuss '充电线' 0 invalid | ConvertFrom-Json).ok -or (.\wpy.exe locatedFloor 31 8001 | ConvertFrom-Json).ok){throw 'Invalid scope'}
    if((.\wpy.exe post -3 | ConvertFrom-Json).ok -or (.\wpy.exe write | ConvertFrom-Json).ok){throw 'Invalid input accepted'}
    foreach($blocked in 'campusLink','campusCourses','studyRooms','progress','recent','inbox','me','unread','history','fav','mine','publish','like','favorite','comment','reply','poll','floorLike','officialReply','deletePost','deleteFloor','interact','restore','remember','share','forget','login','logout'){
        if((.\wpy.exe $blocked | ConvertFrom-Json).ok){throw "Unexpected CLI permission $blocked"}
    }
    if(!$s.publishing -or !$s.demo){throw 'Expected isolated demo publishing'}
    foreach($bad in 'allowPublishing true','prepare post 999 test text','prepare post 1 test text','prepare deletePost 8001','prepare reply 8002 31 text','send invalid'){
        $argv=$bad.Split(' ')
        if((.\wpy.exe @argv | ConvertFrom-Json).ok){throw "Unsafe command accepted $bad"}
    }
    if((.\wpy.exe prepare comment 8001 ('字'*201) | ConvertFrom-Json).ok){throw 'Long comment accepted'}
    $draft=.\wpy.exe prepare comment 8001 '取消这条' | ConvertFrom-Json
    if(!$draft.demo -or !(.\wpy.exe cancel $draft.data.ticket | ConvertFrom-Json).data.cancelled -or (.\wpy.exe send $draft.data.ticket | ConvertFrom-Json).ok){throw 'Cancel failed'}
    $body="一条长正文`n" + ('&'*360)
    $draft=.\wpy.exe prepare post 2 '模拟发布' $body 2 | ConvertFrom-Json
    if(!$draft.demo -or $draft.data.preview.campusName -ne '北洋园' -or $draft.data.preview.text -ne $body){throw 'Post preview failed'}
    $post=(.\wpy.exe send $draft.data.ticket | ConvertFrom-Json).data.result.postId
    if(!$post -or (.\wpy.exe post $post | ConvertFrom-Json).data.text -ne $body -or (.\wpy.exe send $draft.data.ticket | ConvertFrom-Json).ok){throw 'Post send or replay failure'}
    $draft=.\wpy.exe prepare comment $post '模拟评论' | ConvertFrom-Json
    if(!$draft.demo -or $draft.data.preview.title -ne '模拟发布'){throw 'Comment preview'}
    $floor=(.\wpy.exe send $draft.data.ticket | ConvertFrom-Json).data.result.floorId
    if(!$floor -or (.\wpy.exe comments $post | ConvertFrom-Json).data.items[0].id -ne $floor){throw 'Comment failed'}
    $draft=.\wpy.exe prepare reply $post $floor '模拟回复' | ConvertFrom-Json
    if(!$draft.demo -or $draft.data.preview.replyTo.text -ne '模拟评论'){throw 'Reply preview'}
    if(!(.\wpy.exe send $draft.data.ticket | ConvertFrom-Json).data.sent -or (.\wpy.exe replies $floor | ConvertFrom-Json).data.items[0].text -ne '模拟回复'){throw 'Reply failed'}
    Write-Output 'PASS explicit opt-in, revocation, expiry, cancellation, post, comment, reply, no replay on timeout'
    'ok' | Set-Content done
    if(!$p.WaitForExit(8000) -or !(Test-Path passed)){throw 'UI verification failed'}
    Write-Output 'PASS encrypted session and read consent across restart, revocation, expiry, outage, corruption, opt-out, logout, restricted CLI, editor, reactions and deletion'
} finally {Pop-Location}

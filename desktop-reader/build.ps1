param([switch]$QA,[string]$Sdk)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
$version = '1.0.4402.50'
if (!$Sdk) { $Sdk = ".build/sdk-$version" }
if (!(Test-Path -LiteralPath $Sdk)) {
    $Sdk = ".build/sdk-$version"
    if (!(Test-Path -LiteralPath $Sdk)) {
        New-Item -ItemType Directory -Force .build | Out-Null
        Invoke-WebRequest "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/$version/microsoft.web.webview2.$version.nupkg" -OutFile .build/sdk.zip
        Expand-Archive .build/sdk.zip $Sdk -Force
    }
}
$out = if ($QA) {'.build/check'} else {'release'}
New-Item -ItemType Directory -Force $out,.build | Out-Null
Copy-Item "$Sdk/lib/net462/Microsoft.Web.WebView2.Core.dll","$Sdk/lib/net462/Microsoft.Web.WebView2.WinForms.dll","$Sdk/build/native/x64/WebView2Loader.dll" $out -Force
Copy-Item "$Sdk/LICENSE.txt" "$out/WebView2-LICENSE.txt" -Force
Copy-Item OFL.txt "$out/NotoSansSC-LICENSE.txt" -Force
Copy-Item ../LICENSE "$out/LICENSE.txt" -Force
Add-Type -AssemblyName System.Drawing
# Reuse the Flutter project's images directly. The keys are the names used by app.js.
$assets=(Resolve-Path ../assets).Path
$icons=[ordered]@{
    'ai' = 'images/ai.png'
    'ai_grey' = 'images/ai_grey.png'
    'building' = 'images/account/3.0x/building.png'
    'circle' = 'images/schedule/circle.png'
    'daily' = 'svg_pics/lake_butt_icons/daily.png'
    'dislike_filled' = 'images/lake_butt_icons/dislike_filled.png'
    'dislike_outlined' = 'images/lake_butt_icons/dislike_outlined.png'
    'email' = 'images/email.png'
    'favorite_filled' = 'images/lake_butt_icons/favorite_filled.png'
    'favorite_outlined' = 'images/lake_butt_icons/favorite_outlined.png'
    'gpa' = 'svg_pics/lake_butt_icons/gpa.png'
    'history' = 'images/history.png'
    'home' = 'images/home.png'
    'home_grey' = 'images/home_grey.png'
    'ic_launcher' = 'images/app_icons/ic_launcher.png'
    'image' = 'images/lake_butt_icons/image.png'
    'kpw' = 'svg_pics/lake_butt_icons/kpw.png'
    'lake' = 'images/lake.png'
    'lake_grey' = 'images/lake_grey.png'
    'like_filled' = 'images/lake_butt_icons/like_filled.png'
    'like_outlined' = 'images/lake_butt_icons/like_outlined.png'
    'mapIcon' = 'images/schedule/add.png'
    'my' = 'images/my.png'
    'my_grey' = 'images/my_grey.png'
    'myfav' = 'images/myfav.png'
    'mymsg' = 'images/mymsg.png'
    'news' = 'svg_pics/lake_butt_icons/news.png'
    'room' = 'images/studyroom_icons/room.png'
    'sample2' = 'svg_pics/lake_butt_icons/sample2.png'
    'schoollist' = 'images/schedule/list.png'
    'schoolrefresh' = 'images/schedule/refresh.png'
    'setting' = 'images/setting.png'
    'uil_comment-alt-dots' = 'images/lake_butt_icons/uil_comment-alt-dots.png'
    'wiki' = 'svg_pics/lake_butt_icons/wiki.png'
}
$images=[ordered]@{}
foreach ($entry in $icons.GetEnumerator()) {
    $path=Join-Path $assets $entry.Value
    $images[$entry.Key]='data:image/png;base64,'+[Convert]::ToBase64String([IO.File]::ReadAllBytes($path))
}
$images | ConvertTo-Json -Compress | Set-Content .build/assets.json -Encoding utf8
$srcImage = [Drawing.Image]::FromFile((Join-Path $assets $icons.ic_launcher))
$bmp = [Drawing.Bitmap]::new($srcImage,64,64)
$srcImage.Dispose()
$ico = [Drawing.Icon]::FromHandle($bmp.GetHicon())
$stream = [IO.File]::Create("$PSScriptRoot/.build/reader.ico")
$ico.Save($stream)
$stream.Dispose()

$bmp.Dispose()
$common = @('/nologo','/optimize+','/platform:x64','/codepage:65001','/r:System.Web.Extensions.dll','/win32icon:.build\reader.ico')
$cli = if ($QA) {"/define:CLI,QA"} else {"/define:CLI"}
& $csc @common /target:exe $cli "/out:$out/wpy.exe" Bridge.cs
if ($LASTEXITCODE) {throw "CLI build failed"}
$extra = if ($QA) { @('/define:QA','Checks.cs') } else { @() }
$extra += @('Campus.cs','Academics.cs','/resource:eams.js,eams','/resource:campus.js,campus','/resource:campus.css,campusStyle')
foreach($relative in 'school_map/byy.png','school_map/wjl.png','calender/first.jpg','calender/second.jpg'){
    $file=Get-Item -LiteralPath "$assets/images/$relative"
    $extra+="/resource:$($file.FullName),campus.$($file.Name)"
}
& $csc @common /target:winexe "/out:$out/微北洋.exe" "/r:$out/Microsoft.Web.WebView2.Core.dll" "/r:$out/Microsoft.Web.WebView2.WinForms.dll" /r:System.Net.Http.dll /r:System.Web.dll /r:System.Security.dll /resource:..\assets\fonts\zh\NotoSansSC-Medium.otf,noto /resource:index.html,index /resource:style.css,style /resource:app.js,script /resource:search.js,search /resource:visitor.js,visitor /resource:local.js,local /resource:progress.js,progress /resource:.build\assets.json,art @extra Desktop.cs Progress.cs Publishing.cs LocalSql.cs Archive.cs ArchiveSync.cs ArchiveEstimate.cs Forum.cs Search.cs Discussion.cs Session.cs Interact.cs DemoBoard.cs Bridge.cs Examples.cs PublicConfig.cs
if ($LASTEXITCODE) {throw "Desktop build failed"}
if (Test-Path README.md) { Copy-Item README.md "$out/说明.md" -Force }

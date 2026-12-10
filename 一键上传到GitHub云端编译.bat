@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo ================================================================
echo   iPhone《实况导入》App — 一键推送到 GitHub 自动云端编译 IPA
echo ================================================================
echo.
echo 请先在 https://github.com/new 新建一个空的私有仓库（Private），
echo 不要勾选 Add a README，然后复制仓库的 HTTPS 地址（如 https://github.com/你的名字/live-inbox.git）
echo.
set /p REPO_URL=请粘贴你的 GitHub 仓库地址并按回车: 
if "%REPO_URL%"=="" (
  echo 未输入仓库地址，已取消。
  pause
  exit /b 1
)

where git >nul 2>nul
if errorlevel 1 (
  echo [提示] 本机未检测到 Git 命令行，请直接在 GitHub 网页上传本目录文件（注意包含 .github 文件夹）。
  pause
  exit /b 1
)

if not exist ".git" (
  git init
  git branch -M main
)
git add -A
git commit -m "Build LivePhotoInbox iOS App" 2>nul
git remote remove origin 2>nul
git remote add origin "%REPO_URL%"
echo.
echo 正在推送到 GitHub（若弹出 GitHub 登录窗口请按提示授权）...
git push -u origin main --force
if errorlevel 1 (
  echo.
  echo ❌ 推送失败，请检查仓库地址是否正确或网络是否畅通。
  pause
  exit /b 1
)

echo.
echo ✅ 推送成功！请打开你的 GitHub 仓库页面 -> 点击顶部【Actions】标签页，
echo    等待约 1~2 分钟变绿勾后，在页面底部【Artifacts】即可下载编译好的 LivePhotoInbox-IPA！
echo.
pause

@echo off
setlocal EnableExtensions
REM GDLlama Build (clang-cl + Ninja + Vulkan dynamic backend)

set "SRC=C:\Users\LucasZou\Desktop\Code\GDLlama-master-modified"
set "GAME=C:\Users\LucasZou\Desktop\Code\Wanderer Tales"
set "BUILD=%SRC%\build"
set "ADDON=%GAME%\addons\godot_llm"
set "VSVCVARS=C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools\VC\Auxiliary\Build\vcvarsall.bat"

if not exist "%VSVCVARS%" (
  echo ERROR: vcvarsall.bat not found: "%VSVCVARS%"
  goto :fail
)

call "%VSVCVARS%" x64
if errorlevel 1 goto :fail

cd /d "%SRC%" || goto :fail

echo === STEP 1: Generate Godot bindings ===
cd /d "%SRC%\godot-cpp" || goto :fail
call SCons platform=windows target=template_release use_clang=yes -j11
if errorlevel 1 goto :fail
cd /d "%SRC%" || goto :fail

echo === STEP 2: Configure (Vulkan dynamic backend) ===
if exist "%BUILD%" rmdir /s /q "%BUILD%"
mkdir "%BUILD%" || goto :fail
cd /d "%BUILD%" || goto :fail

cmake .. ^
  -G Ninja ^
  -DCMAKE_BUILD_TYPE=Release ^
  -DCMAKE_C_COMPILER=clang-cl ^
  -DCMAKE_CXX_COMPILER=clang-cl ^
  -DGGML_BACKEND_DL=ON ^
  -DGGML_NATIVE=OFF ^
  -DLLAMA_VULKAN=ON ^
  -DGGML_VULKAN=ON ^
  -DGGML_CUDA=OFF ^
  -DLLAMA_NATIVE=OFF ^
  -DBUILD_TESTING=OFF
if errorlevel 1 goto :fail

echo === STEP 3: Build ===
ninja -j11
if errorlevel 1 goto :fail

echo === STEP 4: Install ===
ninja install
if errorlevel 1 goto :fail

echo === STEP 5: Copy clean addon to game ===
if exist "%ADDON%" rmdir /s /q "%ADDON%"
xcopy /E /I /Y "%SRC%\install\gpu\addons\godot_llm" "%ADDON%"
if errorlevel 1 goto :fail

echo === STEP 6: Copy Vulkan loader into addon bin ===
copy /Y "%WINDIR%\System32\vulkan-1.dll" "%ADDON%\bin\"
if errorlevel 1 goto :fail

echo === DONE ===
echo Built from: "%SRC%"
echo Installed to: "%ADDON%"
endlocal
pause
exit /b 0

:fail
set "ERR=%errorlevel%"
echo.
echo === BUILD FAILED / STOPPED ===
echo ErrorLevel: %ERR%
echo Current directory: %CD%
echo Keep this window open and copy the last error lines if needed.
endlocal
pause
exit /b %ERR%

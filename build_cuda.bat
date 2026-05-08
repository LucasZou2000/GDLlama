@echo off
setlocal EnableExtensions
REM GDLlama Build (MSVC + Ninja + CUDA dynamic backend)

set "SRC=C:\Users\LucasZou\Desktop\Code\GDLlama-master-modified"
set "GAME=C:\Users\LucasZou\Desktop\Code\Wanderer Tales"
set "BUILD=%SRC%\build"
set "ADDON=%GAME%\addons\godot_llm"
set "VSVCVARS=C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools\VC\Auxiliary\Build\vcvarsall.bat"

if not exist "%VSVCVARS%" (
  echo ERROR: vcvarsall.bat not found: "%VSVCVARS%"
  goto :fail
)

if "%CUDA_PATH%"=="" (
  if exist "C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.2\bin" set "CUDA_PATH=C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.2"
)

if "%CUDA_PATH%"=="" (
  echo ERROR: CUDA_PATH is not set and CUDA v13.2 was not found.
  goto :fail
)

if not exist "%CUDA_PATH%\bin\nvcc.exe" (
  echo ERROR: nvcc.exe not found under "%CUDA_PATH%\bin"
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

echo === STEP 2: Configure (CUDA dynamic backend, RTX 3060 Ti sm_86) ===
if exist "%BUILD%" rmdir /s /q "%BUILD%"
mkdir "%BUILD%" || goto :fail
cd /d "%BUILD%" || goto :fail

cmake .. ^
  -G Ninja ^
  -DCMAKE_BUILD_TYPE=Release ^
  -DCMAKE_C_COMPILER=cl.exe ^
  -DCMAKE_CXX_COMPILER=cl.exe ^
  -DCMAKE_CUDA_COMPILER="%CUDA_PATH%\bin\nvcc.exe" ^
  -DCMAKE_CUDA_ARCHITECTURES=86 ^
  -DCMAKE_CUDA_FLAGS="-Xcompiler=/Zc:preprocessor" ^
  -DGGML_BACKEND_DL=ON ^
  -DGGML_NATIVE=OFF ^
  -DGGML_CUDA=ON ^
  -DGGML_VULKAN=OFF ^
  -DLLAMA_NATIVE=OFF ^
  -DLLAMA_VULKAN=OFF ^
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

echo === STEP 6: Copy CUDA runtime DLLs into addon bin ===
copy /Y "%CUDA_PATH%\bin\x64\cudart64_*.dll" "%ADDON%\bin\"
if errorlevel 1 goto :fail
copy /Y "%CUDA_PATH%\bin\x64\cublas64_*.dll" "%ADDON%\bin\"
if errorlevel 1 goto :fail
copy /Y "%CUDA_PATH%\bin\x64\cublasLt64_*.dll" "%ADDON%\bin\"
if errorlevel 1 goto :fail

echo === DONE ===
echo Built from: "%SRC%"
echo Installed to: "%ADDON%"
echo CUDA runtime copied from: "%CUDA_PATH%\bin"
endlocal
pause
exit /b 0

:fail
set "ERR=%errorlevel%"
if "%ERR%"=="0" set "ERR=1"
echo.
echo === CUDA BUILD FAILED / STOPPED ===
echo ErrorLevel: %ERR%
echo Current directory: %CD%
echo CUDA_PATH: %CUDA_PATH%
echo Keep this window open and copy the last error lines if needed.
endlocal
pause
exit /b %ERR%

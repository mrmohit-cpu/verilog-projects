@echo off
REM Run the testbench in Vivado Simulator (xsim) from the project folder.
REM Open "Vivado 20xx.x Command Prompt" (or run settings64.bat first), then:
REM     scripts\run_xsim.bat          (batch run, prints TEST PASSED/FAILED)
REM     scripts\run_xsim.bat gui      (opens waveform GUI)
if not exist sim mkdir sim
cd sim
call xvlog ..\rtl\sync_fifo.v ..\tb\sync_fifo_tb.v || exit /b 1
call xelab -debug typical tb_sync_fifo -s tb_snap || exit /b 1
if "%1"=="gui" (
  call xsim tb_snap -gui
) else (
  call xsim tb_snap -runall
)
cd ..

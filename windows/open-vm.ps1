# Opens the Test Rig VM's screen. If Hyper-V offers an "enhanced session" with a sign-in box, close that box:
# the basic session shows the signed-in desktop, and the game runs better without the enhanced (remote desktop) session.
param([string]$Name = 'RatsTestRig')
Start-Process vmconnect.exe -ArgumentList "localhost `"$Name`""

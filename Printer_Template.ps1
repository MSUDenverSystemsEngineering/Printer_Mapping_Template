$global:PackageName = "SharedPrinters"

$Path_local_system = "C:\MSUDenver\Printers"
$Path_local_user = "C:\MSUDenver\Printers"

###########################################################################################
# Input values 
$Prt_Server = ""
$Prt_Shares = ""

###########################################################################################


# check if running as system
function Test-RunningAsSystem {
    [CmdletBinding()]
    param()
    process {
        return [bool]($(whoami -user) -match "S-1-5-18")
    }
}

function Invoke-PrinterMapping {
    Param (
        [Parameter(Mandatory = $true)] [string] $Prt_Server,
        [Parameter(Mandatory = $true)] [string[]] $Prt_Shares
    )
    Write-Host "Mapping Printers..."
    # process all Printers from $Prt_Server
    foreach ($Printer in $Prt_Shares) {
        $PrinterShareName = "\\$Prt_Server\$Printer"
        Write-Host "Processing: $PrinterShareName" -ForegroundColor Cyan
        # Check if Printer exists
        $checkPrinterExists = Get-Printer -Name $PrinterShareName -ErrorAction SilentlyContinue
        if ($checkPrinterExists) {
            Write-Host "  $Printer is installed!"
        } else {
            # try/catch adding printer
            try {
                Add-Printer -ConnectionName "$PrinterShareName" -ErrorAction Stop
            } catch {
                Write-Host "Error adding $PrinterShareName" -ForegroundColor Red
                Write-Host $_
                Write-Host " "
            }
        }
    }
    Write-Host "--------------------------------------------------------------------------"
}
# Processing Printers in user context
if (-not (Test-RunningAsSystem)) {
    Start-Transcript -Path "$Path_local_user\Log\SharedPrinters\$global:PackageName-$env:UserName.log" -Force

    Write-Host "Testing Server connection..."
    $testConnection = $(Test-netConnection $Prt_Server -port 445).TcpTestSucceeded 
    $testConnection
    if($testConnection -eq $true){
        if($Prt_Shares){Invoke-PrinterMapping $Prt_Server $Prt_Shares}
    }

    Stop-Transcript
}

#!ENDUSERCONTEXT!#

# Create Scheduled Task as System
if (Test-RunningAsSystem) {

    Start-Transcript -Path "$Path_local_system\Log\$global:PackageName-$env:UserName.log" -Force
    Write-Host "Processing scheduled task which will run on user logon and network changes..."

    # get this script content
    $currentScript = Get-Content -Path $($PSCommandPath)
    $schtaskScript = $currentScript
    $scriptSavePath = $(Join-Path -Path "$Path_local_system\Data" -ChildPath "printer-mapping")
    # Create Path if not exists
    if (-not (Test-Path $scriptSavePath)) {New-Item -ItemType Directory -Path $scriptSavePath -Force}
    # Save this file on local computer
    $PS_PathName = "$global:PackageName.ps1"
    $PS_ScriptPath = $(Join-Path -Path $scriptSavePath -ChildPath $PS_PathName)
    Write-Host "Saving script on localy ($PS_ScriptPath)..."
    $schtaskScript | Out-File -FilePath $PS_ScriptPath -Force
    
    # Register scheduled task to run for all users, triggers: logon and network changes
    $schtaskName = "$global:PackageName"
    Write-Host "Creating ScheduledTask ($schtaskName)..."
    $schtaskDescription = "Map network printers on logon and network change. "

    $trigger1 = New-ScheduledTaskTrigger -AtLogOn
    
    # Execute as user
    $principal= New-ScheduledTaskPrincipal -GroupId "S-1-5-32-545" -Id "Author"
    
    # Call the PowerShell script directly
    $action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-WindowStyle Hidden -nologo -executionpolicy Bypass -File `"$PS_ScriptPath`""
    $settings= New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    $null = Register-ScheduledTask -TaskName $schtaskName -Trigger $trigger1 -Action $action -Principal $principal -Settings $settings -Description $schtaskDescription -Force
        
    Stop-Transcript

}
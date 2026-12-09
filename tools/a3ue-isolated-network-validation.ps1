function Get-A3UEIsolatedServerPortDiagnostics {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][ValidateRange(2302, 65000)][int]$Port,
        [Parameter(Mandatory = $true)][int]$ProcessId,
        [int[]]$AdditionalProcessIds = @(),
        [int]$AllowedPlayerClientUdpProcessId = 0,
        [Parameter(Mandatory = $true)][object[]]$UdpEndpoints,
        [Parameter(Mandatory = $true)][object[]]$TcpListeners,
        [object[]]$TcpConnections = @()
    )

    $ports = @($Port..($Port + 4))
    $processIds = @($ProcessId) + @($AdditionalProcessIds) | Select-Object -Unique
    $ownedUdp = @($UdpEndpoints | Where-Object {
        [int]$_.OwningProcess -in $processIds
    })
    $gameUdp = @($ownedUdp | Where-Object { [int]$_.OwningProcess -eq $ProcessId -and [int]$_.LocalPort -eq $Port })
    $allowedAddresses = @('127.0.0.1', '::1', '::ffff:127.0.0.1')
    $ownedTcp = @($TcpListeners | Where-Object {
        [int]$_.OwningProcess -in $processIds
    })
    # Arma clients bind a block of IPv4 wildcard UDP sockets from the OS dynamic
    # range. Permit those only for the explicitly identified player-client PID;
    # server and HC endpoints remain subject to the original loopback-only check.
    $allowedPlayerClientUdp = @($ownedUdp | Where-Object {
        [int]$AllowedPlayerClientUdpProcessId -gt 0 -and
        [int]$_.OwningProcess -eq [int]$AllowedPlayerClientUdpProcessId -and
        [string]$_.LocalAddress -eq '0.0.0.0' -and
        [int]$_.LocalPort -ge 49152 -and [int]$_.LocalPort -le 65535
    })
    $nonLoopbackUdp = @($ownedUdp | Where-Object {
        $_.LocalAddress -notin $allowedAddresses -and
        -not ([int]$AllowedPlayerClientUdpProcessId -gt 0 -and
            [int]$_.OwningProcess -eq [int]$AllowedPlayerClientUdpProcessId -and
            [string]$_.LocalAddress -eq '0.0.0.0' -and
            [int]$_.LocalPort -ge 49152 -and [int]$_.LocalPort -le 65535)
    })
    $nonLoopbackTcp = @($ownedTcp | Where-Object { $_.LocalAddress -notin $allowedAddresses })
    $ownedTcpConnections = @($TcpConnections | Where-Object {
        [int]$_.OwningProcess -in $processIds -and
        [string]$_.State -notin @('Listen', 'Bound') -and
        [string]$_.RemoteAddress -and
        [string]$_.RemoteAddress -notin @('0.0.0.0', '::', '127.0.0.1', '::1', '::ffff:127.0.0.1') -and
        [int]$_.RemotePort -gt 0
    })
    $externalTcpConnections = @($ownedTcpConnections | ForEach-Object {
        [pscustomobject]@{
            OwningProcess = [int]$_.OwningProcess
            LocalAddress = [string]$_.LocalAddress
            LocalPort = [int]$_.LocalPort
            RemoteAddress = [string]$_.RemoteAddress
            RemotePort = [int]$_.RemotePort
            State = [string]$_.State
        }
    })

    return [pscustomobject]@{
        Valid = ($gameUdp.Count -gt 0 -and $nonLoopbackUdp.Count -eq 0 -and $nonLoopbackTcp.Count -eq 0)
        ProcessId = $ProcessId
        ProcessIds = @($processIds)
        ExpectedPorts = $ports
        GameUdpFound = ($gameUdp.Count -gt 0)
        OwnedUdp = @($ownedUdp | ForEach-Object { [pscustomobject]@{ OwningProcess = [int]$_.OwningProcess; LocalAddress = [string]$_.LocalAddress; LocalPort = [int]$_.LocalPort } })
        AllowedPlayerClientUdp = @($allowedPlayerClientUdp | ForEach-Object { [pscustomobject]@{ OwningProcess = [int]$_.OwningProcess; LocalAddress = [string]$_.LocalAddress; LocalPort = [int]$_.LocalPort } })
        NonLoopbackUdp = @($nonLoopbackUdp | ForEach-Object { [pscustomobject]@{ OwningProcess = [int]$_.OwningProcess; LocalAddress = [string]$_.LocalAddress; LocalPort = [int]$_.LocalPort } })
        OwnedTcp = @($ownedTcp | ForEach-Object { [pscustomobject]@{ OwningProcess = [int]$_.OwningProcess; LocalAddress = [string]$_.LocalAddress; LocalPort = [int]$_.LocalPort } })
        NonLoopbackTcp = @($nonLoopbackTcp | ForEach-Object { [pscustomobject]@{ OwningProcess = [int]$_.OwningProcess; LocalAddress = [string]$_.LocalAddress; LocalPort = [int]$_.LocalPort } })
        ExternalTcpConnections = @($externalTcpConnections)
        ExternalTcpEgressObserved = ($externalTcpConnections.Count -gt 0)
    }
}

function Write-A3UEAllowedPlayerClientUdpObservations([object]$NetworkStatus, [string]$OutputPath, [System.Collections.Generic.HashSet[string]]$Seen) {
    foreach ($endpoint in $NetworkStatus.AllowedPlayerClientUdp) {
        if ($Seen.Count -ge 256) { break }
        $key = '{0}|{1}|{2}' -f $endpoint.OwningProcess, $endpoint.LocalAddress, $endpoint.LocalPort
        if (-not $Seen.Add($key)) { continue }
        $row = [ordered]@{
            observedAtUtc = [datetime]::UtcNow.ToString('o')
            owningProcess = [int]$endpoint.OwningProcess
            localAddress = [string]$endpoint.LocalAddress
            localPort = [int]$endpoint.LocalPort
            classification = 'player-client-ephemeral-udp-wildcard'
        }
        [System.IO.File]::AppendAllText($OutputPath, (($row | ConvertTo-Json -Compress) + [Environment]::NewLine), [System.Text.UTF8Encoding]::new($false))
    }
}

function Test-A3UEIsolatedServerPorts {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][ValidateRange(2302, 65000)][int]$Port,
        [Parameter(Mandatory = $true)][int]$ProcessId,
        [Parameter(Mandatory = $true)][object[]]$UdpEndpoints,
        [Parameter(Mandatory = $true)][object[]]$TcpListeners
    )
    return (Get-A3UEIsolatedServerPortDiagnostics @PSBoundParameters).Valid
}

function Get-A3UETcpEndpointSnapshot {
    $connections = @(Get-NetTCPConnection -ErrorAction Stop)
    return [pscustomobject]@{
        Connections = $connections
        Listeners = @($connections | Where-Object { $_.State -eq 'Listen' })
    }
}

function Write-A3UEExternalTcpObservations([object]$NetworkStatus, [string]$OutputPath, [System.Collections.Generic.HashSet[string]]$Seen) {
    foreach ($connection in $NetworkStatus.ExternalTcpConnections) {
        if ($Seen.Count -ge 256) { break }
        $key = '{0}|{1}|{2}|{3}|{4}' -f $connection.OwningProcess, $connection.LocalPort, $connection.RemoteAddress, $connection.RemotePort, $connection.State
        if (-not $Seen.Add($key)) { continue }
        $observation = [ordered]@{
            observedAtUtc = [datetime]::UtcNow.ToString('o')
            owningProcess = $connection.OwningProcess
            localAddress = $connection.LocalAddress
            localPort = $connection.LocalPort
            remoteAddress = $connection.RemoteAddress
            remotePort = $connection.RemotePort
            state = $connection.State
            classification = 'external-tcp-egress-purpose-unverified'
        }
        $line = $observation | ConvertTo-Json -Compress
        [System.IO.File]::AppendAllText($OutputPath, $line + [Environment]::NewLine, [System.Text.UTF8Encoding]::new($false))
        Write-Warning ("Arma process {0} has external TCP {1}:{2} state={3}; recorded separately from loopback game transport." -f $connection.OwningProcess, $connection.RemoteAddress, $connection.RemotePort, $connection.State)
    }
}

function Write-A3UEEndpointValidationFailure([object]$NetworkStatus, [string]$OutputPath, [System.Collections.Generic.HashSet[string]]$Seen) {
    if ($NetworkStatus.Valid -or $Seen.Count -ge 64) { return }
    $udpViolations = @($NetworkStatus.NonLoopbackUdp | ForEach-Object {
        [ordered]@{ owningProcess = [int]$_.OwningProcess; localAddress = [string]$_.LocalAddress; localPort = [int]$_.LocalPort }
    })
    $tcpViolations = @($NetworkStatus.NonLoopbackTcp | ForEach-Object {
        [ordered]@{ owningProcess = [int]$_.OwningProcess; localAddress = [string]$_.LocalAddress; localPort = [int]$_.LocalPort }
    })
    $key = '{0}|{1}' -f (($udpViolations + $tcpViolations | ForEach-Object { '{0}:{1}:{2}' -f $_.owningProcess, $_.localAddress, $_.localPort } | Sort-Object) -join ','), (($NetworkStatus.ProcessIds | Sort-Object) -join ',')
    if (-not $Seen.Add($key)) { return }
    $row = [ordered]@{
        observedAtUtc = [datetime]::UtcNow.ToString('o')
        serverProcessId = [int]$NetworkStatus.ProcessId
        processIds = @($NetworkStatus.ProcessIds | ForEach-Object { [int]$_ })
        expectedPorts = @($NetworkStatus.ExpectedPorts | ForEach-Object { [int]$_ })
        gameUdpFound = [bool]$NetworkStatus.GameUdpFound
        udpViolations = $udpViolations
        tcpListenerViolations = $tcpViolations
        classification = 'loopback-endpoint-validation-failed'
    }
    [System.IO.File]::AppendAllText($OutputPath, (($row | ConvertTo-Json -Compress -Depth 6) + [Environment]::NewLine), [System.Text.UTF8Encoding]::new($false))
}

function Get-A3UEIsolatedPortOccupancy {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][ValidateRange(2302, 65000)][int]$Port)

    $udp = @()
    try { $udp = @(Get-NetUDPEndpoint -LocalPort $Port -ErrorAction Stop) }
    catch {
        if ($_.FullyQualifiedErrorId -ne 'CmdletizationQuery_NotFound_LocalPort,Get-NetUDPEndpoint') { throw }
    }

    $tcp = @()
    try { $tcp = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop) }
    catch {
        if ($_.FullyQualifiedErrorId -ne 'CmdletizationQuery_NotFound,Get-NetTCPConnection') { throw }
    }

    return [pscustomobject]@{ UdpInUse = ($udp.Count -gt 0); TcpInUse = ($tcp.Count -gt 0) }
}

function Get-A3UEIsolatedPortConflict {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][ValidateRange(2302, 64996)][int]$Port)

    foreach ($candidatePort in $Port..($Port + 4)) {
        $occupancy = Get-A3UEIsolatedPortOccupancy -Port $candidatePort
        if ($occupancy.UdpInUse) { return [pscustomobject]@{ Protocol = 'UDP'; Port = $candidatePort } }
        if ($occupancy.TcpInUse) { return [pscustomobject]@{ Protocol = 'TCP'; Port = $candidatePort } }
    }
    return $null
}

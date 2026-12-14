# SQL Server FCI on Azure VMs: DNN setup and verification
# Run in PowerShell as a DOMAIN admin (for example AMOD\username), not a local account.
# Names match the lab: role "SQL Server (AMODFCI)", DNN DNS name "amodfcidnn".
# Treat this as lab notes, not a hardened deployment script.

# ------------------------------------------------------------
# 1. Create the Distributed Network Name in the FCI role (run on a cluster node)
# ------------------------------------------------------------
Add-ClusterResource -Name "amod-dnn" -ResourceType "Distributed Network Name" -Group "SQL Server (AMODFCI)"
Get-ClusterResource -Name "amod-dnn" | Set-ClusterParameter -Name DnsName -Value "amodfcidnn"
Start-ClusterResource -Name "amod-dnn"

# Afterwards, in Failover Cluster Manager: Roles > SQL Server (AMODFCI) > Resources tab,
# take the SQL Server resource offline and bring it online again.

# ------------------------------------------------------------
# 2. Open the SQL Server port in the Windows firewall (run on BOTH nodes)
# ------------------------------------------------------------
New-NetFirewallRule -DisplayName "SQL 1433" -Direction Inbound -Protocol TCP -LocalPort 1433 -Action Allow

# ------------------------------------------------------------
# 3. Verify from another machine (I ran this from the domain controller, on a different subnet)
# ------------------------------------------------------------
nslookup amodfcidnn                         # should list the IPs of both nodes
Test-NetConnection amodfcidnn -Port 1433    # TcpTestSucceeded should be True

# Check each node separately. Before a failover, the node running SQL Server should show True
# and the other False. After a failover the two should swap.
Test-NetConnection 10.0.2.4 -Port 1433 | Select-Object ComputerName, RemotePort, TcpTestSucceeded
Test-NetConnection 10.0.2.5 -Port 1433 | Select-Object ComputerName, RemotePort, TcpTestSucceeded

# ------------------------------------------------------------
# 4. Cluster health checks
# ------------------------------------------------------------
Get-ClusterNode
Get-ClusterGroup "SQL Server (AMODFCI)" | Select-Object Name, OwnerNode, State
Get-ClusterResource | Format-Table Name, State, OwnerGroup, OwnerNode -AutoSize

# Move the role to the other node (I used the Failover Cluster Manager GUI for this):
# Move-ClusterGroup -Name "SQL Server (AMODFCI)" -Node AmodComp2

# ------------------------------------------------------------
# 5. First place to look if the role fails to start
# ------------------------------------------------------------
Get-Content "C:\ClusterStorage\Volume1\MSSQL15.AMODFCI\MSSQL\Log\ERRORLOG" -Tail 40

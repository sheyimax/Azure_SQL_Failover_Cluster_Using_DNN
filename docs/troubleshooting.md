# Troubleshooting log

Each entry lists what I saw, the cause, and the fix. Entries marked "likely" are explanations I did not fully confirm.

## 1. VM deployment fails with `BadRequest` on a Marketplace image

- **Symptom:** deployment validation failed with an error saying the offer from a third-party publisher cannot be purchased, mentioning a payment instrument check (`nopi_check`).
- **Cause (likely):** I picked a third-party Windows Server image from the Marketplace list. An Azure for Students subscription generally cannot buy paid third-party Marketplace offers.
- **Fix:** use Microsoft's own image: **Windows Server 2019 Datacenter** from the standard image list (publisher: Microsoft).
- **Tip:** a **SQL Server settings** tab on the VM creation form means a SQL Server image is selected. A domain controller should use the plain Windows Server image.

## 2. Cannot RDP to the VM

- **Symptom:** the portal's NSG diagnostic showed "Traffic denied to port 3389" with `DefaultRule_DenyAllInBound`.
- **Cause:** the network security group had no rule allowing RDP.
- **Fix:** add an inbound rule: source = my own IP, destination port 3389, action Allow, priority 1000. Do not use "Any" as the source.

## 3. Warning during AD DS promotion: "A delegation for this DNS server cannot be created"

- **Symptom:** a yellow warning in the DNS Options step.
- **Cause:** a brand-new forest has no parent DNS zone to delegate to.
- **Fix:** none needed. It is a warning, not an error. Continue the wizard.

## 4. `AllocationFailed` when creating the second VM in the availability set

- **Symptom:** "Allocation failed. If you are trying to add a new VM to an Availability Set ... it is possible that the cluster is out of capacity."
- **Cause:** an availability set is tied to one hardware cluster. The second VM had to fit in the same cluster as the first.
- **Fix:** delete the leftover resources from the failed deployment (VM, NIC, public IP, NSG, disks), deallocate the first VM, then recreate the second VM with the same size in the same availability set.

## 5. Premium SSD v2 disk cannot be attached to a VM in an availability set

- **Symptom:** "Managed disks with `PremiumV2_LRS` storage account type cannot be used with Virtual Machines in Availability Sets."
- **Cause:** I created the shared disk as **Premium SSD v2**, which is a different disk type from regular Premium SSD.
- **Fix:** delete it and recreate it as **Premium SSD (locally-redundant)** with *Enable shared disk* = Yes and *Max shares* = 2.

## 6. "Virtual machine agent status is not ready"

- **Symptom:** a warning banner on the VM page.
- **Cause:** the VM was stopped (deallocated). The agent only reports Ready while the VM is running.
- **Fix:** start the VM and wait a few minutes after it shows Running.

## 7. Create Cluster wizard: "You do not have administrative privileges on the server"

- **Symptom:** red error when adding the second node.
- **Cause:** I was signed in with the VM's **local** account (`whoami` showed `amodcomp1\...`). A local account on one machine has no rights on another.
- **Fix:** add the domain account to **Domain Admins** on the domain controller, **sign out completely** (closing the RDP window does not sign you out), and reconnect with RDP using the domain account (`AMOD\username`). Verify with `whoami`.

## 8. Failover Cluster Manager: "Access is denied" when connecting to the cluster

- **Symptom:** `0x80070005 (E_ACCESSDENIED)` on Connect to Cluster, and the cluster list was empty.
- **Cause:** same as entry 7. I was signed in locally on the node.
- **Fix:** sign in as the domain account.

## 9. Shared disk used as the cluster witness

- **Symptom:** the cluster summary showed *Witness: Cluster Disk 1*.
- **Cause:** the wizard added the shared disk automatically and used it as a disk witness. A disk used as the witness cannot hold SQL Server data.
- **Fix:** configure quorum with a **Cloud Witness** (Azure storage account), then add the disk for SQL Server. Next time, clear *Add all eligible storage to the cluster* in the wizard.
- **Screenshots:** [FCI-25](../images/FCI-25.png) (disk as witness) and [FCI-28](../images/FCI-28.png) (Cloud Witness).

## 10. SSMS cannot connect to the FCI name

- **Symptom:** `Named Pipes Provider, error: 40 ... error: 64: The specified network name is no longer available` when connecting to `AMOD-FCI`, and `SQL Network Interfaces, error: 26 - Error Locating Server/Instance Specified` when connecting to `AMOD-FCI\AMODFCI` ([FCI-48](../images/FCI-48.png)).
- **Cause (likely):** Azure does not make a cluster IP reachable from other machines on its own. A VNN normally needs an Azure internal load balancer. I did not build one, so this is not fully confirmed. The instance was also still using a dynamic port at that point.
- **Fix:** set a static TCP port (1433) on the named instance, open the port in the Windows firewall, and create a **Distributed Network Name** instead of a load balancer.
- **Screenshots:** [FCI-49](../images/FCI-49.png) (firewall), [FCI-50](../images/FCI-50.png) (static port), [FCI-51](../images/FCI-51.png) (DNN), [FCI-54](../images/FCI-54.png) (connected).

## 11. Static port and the leftover standalone SQL instance

- **Symptom / risk:** the Marketplace image leaves a standalone default instance (`MSSQLSERVER`) installed, which listens on port 1433.
- **Fix:** stop and disable `SQL Server (MSSQLSERVER)` and its Agent on both nodes. Leave the services whose names contain the FCI instance name alone, because the cluster controls those.

## 12. Role failed to move back to AmodComp1 (open)

- **Symptom:** cluster event: *Clustered role 'SQL Server (AMODFCI)' has exceeded its failover threshold ... will be left in a failed state.*
- **Cause:** not identified. The event only says SQL Server failed to start repeatedly. The real reason is in the SQL Server `ERRORLOG`.
- **Status:** unresolved. The lab was deleted before I could read the log. Suspects: the standalone instance holding port 1433, a file or tempdb path available on one node only, or a service account problem on the second node.
- **Next time:** read `C:\ClusterStorage\Volume1\MSSQL15.AMODFCI\MSSQL\Log\ERRORLOG` before retrying. Each failed attempt counts toward the failover threshold.

## 13. Azure credit used up faster than expected

- **Cause (likely):** several Premium SSD data disks per SQL VM (created by the Marketplace image), the shared disk, public IPs, and three VMs running while I troubleshot. Premium disks continue to bill when VMs are stopped.
- **Fix:** delete unneeded disks at creation time, set a budget alert, deallocate VMs when pausing, and delete the resource group when finished.
- **Screenshots:** [FCI-18](../images/FCI-18.png) and [FCI-19](../images/FCI-19.png) show the extra 512 / 256 / 256 GiB disks on each SQL VM.

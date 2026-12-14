# Step-by-step walkthrough (with screenshots)

This follows the order in which I built the lab. Screenshots are numbered `FCI-1` to `FCI-56` in the order I took them. Two are left out: one showed a half-edited form and one was a duplicate.

Public IP addresses, subscription and network IDs, my account's directory name, and the storage account key were covered before publishing. The resources have since been deleted.

**Note on the first attempt:** steps 1 and 2 were first built in Spain Central. I then rebuilt everything in South Africa North (resource group `rg-amod-fci`). Screenshots from the first attempt are marked. The rebuild used the same steps with a different address plan: the domain controller on `10.0.1.0/24` (`snet-DR`) and the SQL nodes on `10.0.2.0/24` (`snet-sql`).

---

## 1. Azure foundation (first attempt, Spain Central)

Created a virtual network with a `10.0.0.0/16` address space and subnets for the domain controller and the SQL nodes.

![Create virtual network](../images/FCI-1.png)
*FCI-1: Creating the virtual network `amod-vnet-fci`.*

![VNet overview](../images/FCI-2.png)
*FCI-2: The virtual network overview: address space `10.0.0.0/16` and three subnets.*

## 2. Domain controller

A plain Windows Server VM (no SQL Server image), promoted to a domain controller for a new forest, `amod.local`. The VNet's DNS servers were then changed to point at the domain controller, so the SQL VMs can find the domain.

![Domain controller deployment](../images/FCI-3.png)
*FCI-3: `Amod-DC` deployment complete (first attempt).*

![Custom DNS](../images/FCI-5.png)
*FCI-5: VNet DNS set to Custom, pointing at the domain controller (first attempt).*

![Amod-DC overview](../images/FCI-11.png)
*FCI-11: `Amod-DC` in the rebuild: Standard B2als v2, private IP `10.0.1.4`, subnet `snet-DR`.*

![AD DS and DNS roles](../images/FCI-15.png)
*FCI-15: Server Manager on `Amod-DC` showing the AD DS and DNS roles, domain `amod.local`.*

## 3. SQL VMs and the availability set

Both SQL nodes use the Marketplace image *SQL Server 2019 Developer on Windows Server 2019* and share one availability set, which the shared disk requires.

![AmodComp1 deployment in progress](../images/FCI-6.png)
*FCI-6: `AmodComp1` deploying. The availability set `amod-avset-sql` is created with it.*

![AmodComp1 deployment complete](../images/FCI-7.png)
*FCI-7: `AmodComp1` deployment complete.*

![SQL Server on Azure VMs](../images/FCI-8.png)
*FCI-8: Both VMs listed under SQL Server on Azure VMs, Developer edition.*

![Virtual machines list](../images/FCI-9.png)
*FCI-9: The three VMs. The SQL VMs are stopped (deallocated) to save credit.*

![AmodComp1 overview](../images/FCI-12.png)
*FCI-12: `AmodComp1`: `10.0.2.4`, subnet `snet-sql`, VM generation 1.*

![AmodComp2 overview](../images/FCI-13.png)
*FCI-13: `AmodComp2`: `10.0.2.5`, subnet `snet-sql`, VM generation 2.*

## 4. Joining the domain

Both SQL VMs were joined to `amod.local` after the VNet DNS pointed at the domain controller.

![AmodComp1 in the domain](../images/FCI-16.png)
*FCI-16: `AmodComp1` shows domain `amod.local`.*

![AmodComp2 in the domain](../images/FCI-14.png)
*FCI-14: `AmodComp2` shows domain `amod.local`.*

## 5. The shared disk

A Premium SSD (LRS) with *Enable shared disk* and *Max shares = 2*, attached to both VMs with host caching set to None. It was initialised and formatted on `AmodComp1` only.

![Shared disk overview](../images/FCI-17.png)
*FCI-17: The shared disk: 128 GiB, Premium SSD LRS, max shares 2.*

![AmodComp2 disks](../images/FCI-18.png)
*FCI-18: `AmodComp2` disks: the shared disk at LUN 3. The three large data disks come from the Marketplace image and were not needed.*

![AmodComp1 disks](../images/FCI-19.png)
*FCI-19: `AmodComp1` disks, the same layout.*

![Initialize disk](../images/FCI-20.png)
*FCI-20: Initializing the new disk in Disk Management (MBR).*

![Drive letter](../images/FCI-21.png)
*FCI-21: Assigning drive letter `S:`.*

![Format partition](../images/FCI-22.png)
*FCI-22: Formatting as NTFS with the default allocation unit size.*

![S drive](../images/FCI-23.png)
*FCI-23: The new `S:` volume in File Explorer.*

## 6. The Windows failover cluster

The cluster `amodCluster-fci` was created with the Create Cluster wizard, signed in as a domain account.

![Create cluster wizard](../images/FCI-24.png)
*FCI-24: Create Cluster wizard with both servers.*

![Cluster summary with disk witness](../images/FCI-25.png)
*FCI-25: The cluster summary shows the shared disk (`Cluster Disk 1`) was chosen as the witness automatically.*

![Storage account](../images/FCI-26.png)
*FCI-26: A storage account (LRS) created for the Cloud Witness.*

![Cloud witness wizard](../images/FCI-27.png)
*FCI-27: Configuring the Cloud Witness. The access key is hidden.*

![Quorum summary](../images/FCI-28.png)
*FCI-28: Quorum now uses a Cloud Witness, which frees the shared disk for SQL Server.*

![Disk as Cluster Shared Volume](../images/FCI-29.png)
*FCI-29: The disk added to the cluster as a Cluster Shared Volume, mounted at `C:\ClusterStorage\Volume1`.*

## 7. Installing the SQL Server FCI on the first node (AmodComp1)

Setup option: *New SQL Server failover cluster installation*. Named instance `AMODFCI`, network name `AMOD-FCI`, IP `10.0.2.50`.

![Product updates](../images/FCI-30.png)
*FCI-30: Setup checking for product updates.*

![Install rules](../images/FCI-31.png)
*FCI-31: Install Failover Cluster Rules: 18 passed, 2 warnings (one is the Windows Firewall).*

![Cluster network configuration](../images/FCI-32.png)
*FCI-32: Cluster network configuration: the FCI IP address `10.0.2.50`.*

![Service accounts](../images/FCI-33.png)
*FCI-33: Service accounts (a domain account in this lab; see the security notes in the README).*

![Authentication mode](../images/FCI-34.png)
*FCI-34: Database Engine configuration: mixed mode and the SQL administrators.*

![Data directories](../images/FCI-35.png)
*FCI-35: Data directories placed on the shared volume.*

![Installation complete](../images/FCI-36.png)
*FCI-36: First-node installation complete.*

## 8. Adding the second node (AmodComp2)

Setup option: *Add node to a SQL Server failover cluster*.

![Product updates on node 2](../images/FCI-37.png)
*FCI-37: Product updates on the second node.*

![Add node rules](../images/FCI-38.png)
*FCI-38: Add Node Rules: 18 passed, 2 warnings.*

![Cluster node configuration](../images/FCI-39.png)
*FCI-39: Cluster Node Configuration: instance `AMODFCI`, network name `AMOD-FCI`.*

![Network configuration on node 2](../images/FCI-40.png)
*FCI-40: The existing FCI IP address is reused.*

![Service accounts on node 2](../images/FCI-41.png)
*FCI-41: Service accounts for the second node.*

![Add node complete](../images/FCI-42.png)
*FCI-42: Second node added.*

## 9. Checking the cluster

![Nodes up](../images/FCI-43.png)
*FCI-43: Both nodes show Up.*

![Role running on AmodComp1](../images/FCI-44.png)
*FCI-44: The role `SQL Server (AMODFCI)` is Running on `AmodComp1`.*

## 10. Failover from AmodComp1 to AmodComp2

![Move role dialog](../images/FCI-45.png)
*FCI-45: Moving the clustered role to `AmodComp2`.*

![Role pending](../images/FCI-46.png)
*FCI-46: The role goes Pending while it moves.*

![Role running on AmodComp2](../images/FCI-47.png)
*FCI-47: The role comes back Running on `AmodComp2`.*

## 11. The connection problem

Connecting to the FCI by its own name failed. Connecting to `AMOD-FCI` gave a Named Pipes error 40 / error 64, and `AMOD-FCI\AMODFCI` gave error 26. At that point the instance was still using a dynamic port and the cluster IP was not reachable from other machines.

![SSMS error 26](../images/FCI-48.png)
*FCI-48: SSMS cannot connect to `AMOD-FCI\AMODFCI` (error 26).*

## 12. The fix: firewall, static port and a DNN

![Firewall rule](../images/FCI-49.png)
*FCI-49: Opening TCP port 1433 in the Windows firewall.*

![Static port](../images/FCI-50.png)
*FCI-50: Setting a static TCP port (1433) for the `AMODFCI` instance in SQL Server Configuration Manager.*

![DNN PowerShell](../images/FCI-51.png)
*FCI-51: Creating the Distributed Network Name `amod-dnn` (DNS name `amodfcidnn`) inside the SQL Server role.*

![DNN online](../images/FCI-52.png)
*FCI-52: The role's resources: the Distributed Server Name, the virtual server name `AMOD-FCI`, SQL Server and SQL Server Agent are all Online.*

## 13. Connecting through the DNN

![SSMS connect dialog](../images/FCI-53.png)
*FCI-53: SSMS connecting to `amodfcidnn` using SQL authentication, with *Trust server certificate* ticked.*

![Connected](../images/FCI-54.png)
*FCI-54: Connected to the instance through the DNN. The build shows 15.0.4510.2.*

![DNN name resolution and port test](../images/FCI-55.png)
*FCI-55: From the domain controller (a different subnet): `amodfcidnn` resolves to both node IPs, and a TCP test to port 1433 succeeds.*

![Role summary with DNN](../images/FCI-56.png)
*FCI-56: The role summary now lists the Distributed Network Name `amodfcidnn` next to the client access name `AMOD-FCI`.*

## 14. Not shown: failover back to AmodComp1

Moving the role back to `AmodComp1` failed. The cluster reported that the role had exceeded its failover threshold. I did not capture the SQL Server error log before the lab was deleted, so the root cause is unknown. See [troubleshooting.md](troubleshooting.md), entry 12, for the suspects and what I would check first.

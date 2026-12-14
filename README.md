# SQL Server Failover Cluster Instance on Azure VMs

A hands-on lab to practise SQL Server high availability on Azure virtual machines: a domain, a two-node Windows failover cluster, an Azure shared disk, a Cloud Witness, a SQL Server 2019 failover cluster instance (FCI), and a Distributed Network Name (DNN) for client connections.

Built on December 8-10, 2026 on an Azure for Students subscription. This is a learning lab, not a production design.

## What this lab covers

- Building an Active Directory domain on its own VM and joining two SQL VMs to it
- Creating a two-node Windows Server Failover Cluster (WSFC)
- Using an **Azure shared disk** (Premium SSD, max shares = 2) as the cluster's shared storage
- Configuring a **Cloud Witness** for quorum
- Installing a **SQL Server 2019 FCI** (named instance) on both nodes
- Connecting clients through a **Distributed Network Name (DNN)** instead of an Azure load balancer
- Troubleshooting the errors along the way (see [docs/troubleshooting.md](docs/troubleshooting.md))

## Architecture

```mermaid
flowchart TB
  subgraph vnet["amod-vnet-fci (Azure VNet, South Africa North)"]
    subgraph dcnet["snet-DR 10.0.1.0/24"]
      DC["Amod-DC<br/>AD DS + DNS<br/>10.0.1.4"]
    end
    subgraph sqlnet["snet-sql 10.0.2.0/24"]
      N1["AmodComp1<br/>SQL node<br/>10.0.2.4"]
      N2["AmodComp2<br/>SQL node<br/>10.0.2.5"]
    end
  end
  DISK[("Azure shared disk<br/>Premium SSD LRS")]
  WIT[("Cloud Witness<br/>storage account")]
  N1 --- DISK
  N2 --- DISK
  N1 -.-> WIT
  N2 -.-> WIT
```

Both SQL nodes are in one availability set. Only one node owns the shared disk and runs SQL Server at a time. The other waits as the failover target.

## Environment

| Item | Value |
|---|---|
| Region | South Africa North |
| Domain | `amod.local` (new forest on `Amod-DC`) |
| VM sizes | Standard B2als v2 (2 vCPU, 4 GiB) for all three VMs |
| OS | Windows Server 2019 on the SQL nodes; Windows Server 2025 on the domain controller |
| SQL Server | 2019 Developer Edition (build 15.0.4455 at install; 15.0.4510.2 when I connected later, after Windows updates) |
| Cluster | `amodCluster-fci` (two nodes, Distributed Server Name for the cluster name) |
| Quorum | Cloud Witness (Azure storage account, LRS) |
| Shared disk | Premium SSD LRS, 128 GiB, max shares 2, host caching None, added as a Cluster Shared Volume |
| FCI | Named instance `AMODFCI`, network name `AMOD-FCI`, IP `10.0.2.50`, static TCP port 1433 |
| DNN | Resource `amod-dnn`, DNS name `amodfcidnn` |

## Screenshots

The full step-by-step walkthrough, with all 54 screenshots in the order I built it, is in **[docs/walkthrough.md](docs/walkthrough.md)**. The two proofs that matter most:

![Role running on AmodComp2 after failover](images/FCI-47.png)
*Failover: the role `SQL Server (AMODFCI)` running on `AmodComp2` after I moved it from `AmodComp1`.*

![DNN name resolution and port test from another subnet](images/FCI-55.png)
*DNN: `amodfcidnn` resolves to both node IPs and TCP port 1433 answers from the domain controller on a different subnet.*

![Connected through the DNN](images/FCI-54.png)
*SSMS connected to the instance through `amodfcidnn`.*

## What I built (high level)

1. Created a resource group, a VNet with two subnets, and an availability set.
2. Created `Amod-DC` (plain Windows Server image), promoted it to a domain controller, and pointed the VNet DNS at it.
3. Created two SQL VMs from the Marketplace image (SQL Server 2019 Developer on Windows Server 2019) and joined them to the domain.
4. Installed the Failover Clustering feature and created the cluster with the Create Cluster wizard.
5. Replaced the automatically chosen disk witness with a Cloud Witness, so the shared disk stayed free for SQL Server.
6. Created an Azure shared disk, attached it to both VMs, formatted it on one node, and added it to the cluster.
7. Ran SQL Server setup: **New SQL Server failover cluster installation** on node 1, then **Add node to a SQL Server failover cluster** on node 2.
8. Created a DNN resource in the FCI role and tested connectivity from another subnet.

## Results

| Check | Result |
|---|---|
| Two-node cluster created with domain accounts and Cloud Witness | Worked ([FCI-24 to FCI-28](docs/walkthrough.md#6-the-windows-failover-cluster)) |
| FCI installed on both nodes | Worked ([FCI-30 to FCI-44](docs/walkthrough.md#7-installing-the-sql-server-fci-on-the-first-node-amodcomp1)) |
| Manual failover AmodComp1 to AmodComp2 | Worked ([FCI-45 to FCI-47](docs/walkthrough.md#10-failover-from-amodcomp1-to-amodcomp2)) |
| Connecting through the VNN name `AMOD-FCI` with SSMS | Failed: error 40 / 64 for `AMOD-FCI`, error 26 for `AMOD-FCI\AMODFCI` ([FCI-48](docs/walkthrough.md#11-the-connection-problem)) |
| DNN created; `amodfcidnn` resolves to both node IPs; TCP port 1433 reachable from a different subnet; SSMS connected | Worked ([FCI-51 to FCI-56](docs/walkthrough.md#12-the-fix-firewall-static-port-and-a-dnn)) |
| Failover back to AmodComp1 | **Failed**: role exceeded its failover threshold. The cause was not captured before the lab was deleted |
| VNN with an internal load balancer | Not built |

## VNN vs DNN: what I observed

- **VNN (virtual network name):** the FCI's own name and IP (`AMOD-FCI`, `10.0.2.50`). Connecting to it from another machine failed. My working explanation is that Azure does not make a cluster IP reachable by itself, which is why a VNN normally needs an Azure Load Balancer with a health probe. I did not build the load balancer, so I could not confirm this directly.
- **DNN (distributed network name):** a DNS name that returns the IP of every node. With MultiSubnetFailover enabled, clients find the node that is running SQL Server. No load balancer is needed. `nslookup amodfcidnn` returned both node IPs (`10.0.2.4`, `10.0.2.5`), and `Test-NetConnection` to port 1433 succeeded from the domain controller on a different subnet.

## Open items (what I would check next time)

- The failover back to AmodComp1 failed and I did not identify the root cause. Suspects, none of them confirmed:
  - The standalone SQL instance that comes with the Marketplace image was still running and holding port 1433 on one node.
  - tempdb or another database file location that existed only on one node.
  - A service account or permission problem on the second node.
- Next time, the first step is to read the SQL Server `ERRORLOG` on the shared volume, before retrying the move.
- Build the VNN with an internal load balancer to compare it side by side with the DNN.

## Lessons learned

- A domain account, not the VM's local account, is needed for cluster operations. Several errors came from signing in locally.
- Check which subscription type you have. Azure for Students could not buy third-party Marketplace images.
- Availability sets and shared disks have rules: use Premium SSD (not Premium SSD v2) with an availability set.
- A Marketplace SQL image creates several large Premium data disks by default. Premium disks bill even when the VM is stopped. Delete or shrink what you do not need, set a budget alert, and deallocate VMs when pausing.
- Take screenshots and save commands as you go, because deleting the resource group removes everything.

## Lab shortcuts (not for production)

- SQL Server services ran under a Domain Admin account. A production setup would use dedicated, low-privilege service accounts.
- Mixed-mode authentication with the `sa` login was enabled.
- RDP was reachable through public IPs, restricted to one source IP in the network security group.
- No passwords, keys, or subscription identifiers are included in this repository.

## Repository contents

- [docs/walkthrough.md](docs/walkthrough.md): the step-by-step build with screenshots
- [docs/troubleshooting.md](docs/troubleshooting.md): every error I hit, with cause and fix
- [scripts/dnn-and-verification.ps1](scripts/dnn-and-verification.ps1): the PowerShell I used for the DNN and the checks
- `images/`: 54 screenshots (public IPs, subscription and network IDs, my account's directory name and the storage key covered; the resources are deleted)

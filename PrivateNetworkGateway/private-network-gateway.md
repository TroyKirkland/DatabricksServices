# Private Network Gateway

## Level 100 — What it is

Private Network Gateway (PNG) is a **managed egress path that lets Databricks [[glossary:serverless compute]] reach resources inside your own network through a single gateway** — instead of standing up a separate private endpoint or proxy for every destination. It is configured on an account-level [[glossary:Network Connectivity Configuration (NCC)]] and attached to workspaces; serverless products in those workspaces then use it automatically.

- **One gateway, many destinations**: reach private databases, internal APIs, and on-premises systems (over Direct Connect / VPN / ExpressRoute) without per-resource endpoints.
- **Your controls on the path**: route serverless egress through your own firewalls, security appliances, and dedicated egress IPs for allowlisting.
- **Complements Private Link, does not replace it**: [[glossary:Private Link]] gives direct private access to one cloud-managed resource; PNG gives broad connectivity to *your* network plus customer-controlled inspection and egress. It does **not** move serverless compute into your VPC/VNet.

## Level 200 — The product surface

- **Where it lives**: a gateway object created *inside* an [[glossary:Network Connectivity Configuration (NCC)]] (account-level). Attach the NCC to workspaces; no new object model beyond the NCC.
- **Traffic modes** (`traffic_mode`, set at create):
  - `SPECIFIC_DESTINATIONS` — only the DNS names in the `destinations` field route through the gateway; all other traffic keeps its existing path. Suffix matching (`mydb.contoso.com` also matches `sub.mydb.contoso.com`). **Recommended for most use cases.**
  - `ALL_TRAFFIC` — all remaining serverless egress routes through the gateway, *except* traffic matching a more specific route (e.g. Private Link). Use when every egress must traverse your firewall.
- **AWS inputs you provide**: one subnet (one Availability Zone in preview), one security group, and a cross-account IAM role Databricks assumes. Databricks provisions and manages a **cross-account network interface (ENI)** in your subnet; serverless traffic to configured destinations flows through it.
- **Azure inputs you provide**: a subnet **delegated to `Microsoft.Databricks/workspaces`**; Databricks injects the gateway into it. Onward access to on-prem uses your existing ExpressRoute / VPN.
- **How you author it**: account-level **REST API only** during AWS preview — no UI, no Terraform. (Azure Public Preview is managed through the account console / API.)
- **What uses it**: serverless Databricks Runtime products and serverless AI services in the attached workspaces.

## Level 300 — Architecture

```
Databricks serverless plane (Databricks account)
        │  outbound request from serverless compute
        ▼
  ┌─────────────────────────┐
  │  Egress route evaluation │  (first match wins)
  └─────────────────────────┘
        │
        ├─ 1. Private endpoint rule (Private Link)  ─────► specific cloud-managed resource
        ├─ 2. S3 / DynamoDB gateway endpoints (AWS)  ─────► provider backbone (PNG can't override)
        │     (service endpoints on Azure)
        ├─ 3. Private Network Gateway  ──┐
        └─ 4. Default serverless egress  │
                                         ▼
                    Cross-account network interface (ENI)
                       in YOUR subnet / delegated subnet
                                         │
                                         ▼
                 Your VPC/VNet  →  routing, DNS, security groups,
                 firewalls, Direct Connect / VPN / ExpressRoute
                                         │
                                         ▼
            Private DBs · internal APIs · on-prem systems · controlled internet egress
```

**Routing priority** is evaluated per-destination and the first matching path is used: (1) Private Link private endpoint rules, (2) AWS S3/DynamoDB gateway endpoints (Azure service endpoints), (3) the private network gateway, (4) default Databricks serverless egress. A Private Link rule for a specific resource **always** wins over the gateway — even in `ALL_TRAFFIC` mode.

**Compute placement**: serverless compute stays in the Databricks-managed serverless plane. PNG does not inject compute into your network — it injects a *network interface* into your subnet and routes the selected egress through it, so your existing routing, DNS, and security controls decide what the traffic can reach.

**Security/governance integration**: PNG sits downstream of serverless [[glossary:egress network policy]]. In `SPECIFIC_DESTINATIONS` mode the listed destinations are **automatically allowed** by serverless egress control. In `ALL_TRAFFIC` mode you must **explicitly add** every intended destination to your egress network policy — the gateway routes, but the policy still gates.

## Level 400 — Deep internals

### Object model

- The gateway is a child of an **NCC**; the NCC is account-level and attachable to many workspaces in the same region.
- An NCC supports **at most two gateways**. Gateway and subnet must be in the **same region as the NCC**.
- Attaching the NCC to a workspace makes the gateway available to that workspace's serverless products with no per-cluster configuration.

### Traffic-mode mechanics

- `destinations` is a list of DNS names. In `SPECIFIC_DESTINATIONS` mode, resolution/routing is scoped to those names (with suffix matching); everything else is untouched.
- `ALL_TRAFFIC` captures the *remaining* egress after higher-priority routes, so you can force all internet-bound and private-bound traffic through your appliances — but the egress network policy must list what's allowed, or it's blocked.
- Suffix matching means a parent domain entry covers subdomains; plan the destination list around your DNS hierarchy.

### AWS provisioning path

- You create a cross-account IAM role; Databricks assumes it to create and manage the ENI in your subnet.
- The ENI is **Databricks-managed** but lives in **your** VPC — it is the data-plane handoff point. Your security group on the subnet governs what the ENI can talk to.
- One subnet / one AZ during preview means no built-in multi-AZ redundancy yet — factor this into availability design.

### Azure provisioning path

- Delegate a subnet to `Microsoft.Databricks/workspaces`; the gateway is injected into the delegated subnet.
- Existing ExpressRoute or site-to-site VPN provides the onward hop to on-premises networks; PNG reuses it rather than creating new connectivity.

### DNS and egress IP

- A gateway supports **at most two DNS resolvers**, letting you resolve private/internal names through your own resolvers.
- Because egress leaves from an interface in *your* network, outbound traffic can originate from **your IP ranges** — useful for allowlisting in multi-tenant SaaS targets where the default serverless egress IPs are not acceptable.

### Hard limits (preview)

- **2 gateways per NCC**, **2 DNS resolvers per gateway**, **100 destinations per gateway**.
- One subnet in one Availability Zone (AWS preview).
- Gateway + subnet co-region with the NCC.
- Configuration via account REST API only (no UI/Terraform during AWS preview).
- Does **not** reach AWS-managed services (e.g. S3, DynamoDB) accessed via VPC gateway/interface endpoints — those keep their higher-priority route.

### Mental model

PNG is **"a Databricks-managed NIC parked in your subnet, with a routing table in front of it."** The routing table (Private Link → provider endpoints → PNG → default egress) decides *what* goes through the NIC; your VPC/VNet decides *where it can go*. Use `SPECIFIC_DESTINATIONS` to surgically route a few private targets; reserve `ALL_TRAFFIC` for "everything through my firewall" mandates, and remember the egress policy still has the final say.

---

## Anti-patterns — where you should not use Private Network Gateway

- **Reaching a single cloud-managed service (e.g. one RDS/Azure SQL, one storage account).** Use a [[glossary:Private Link]] private endpoint rule — it's more specific and higher priority.
- **Private connectivity to the Databricks control plane / workspace UI.** That's front-end/back-end Private Link, not PNG.
- **Accessing S3 / DynamoDB from serverless.** Those use gateway/interface endpoints that PNG cannot (and should not) override.
- **Giving classic compute network access.** Classic clusters already run in your VPC/VNet; PNG is a *serverless* egress feature.
- **As a substitute for an egress firewall/policy.** PNG routes traffic; the [[glossary:egress network policy]] is what allows or blocks it — you still need the policy, especially in `ALL_TRAFFIC` mode.
- **High-availability-critical egress during preview.** One subnet / one AZ means no multi-AZ redundancy yet; don't put a zero-downtime dependency on it.
- **Routing hundreds of discrete destinations.** The 100-destination cap and 2-resolver limit mean you should consolidate via suffix matching or `ALL_TRAFFIC`, not enumerate everything.
- **Expecting it to move compute into your VPC.** It injects a network interface, not compute; workloads with data-residency rules that require *compute* in-VPC need classic compute.
- **Terraform/UI-driven IaC during AWS preview.** Only the account REST API is available on AWS right now — don't design a Terraform-first rollout yet.
- **Cross-region egress from one NCC.** Gateway, subnet, and NCC must share a region; multi-region needs multiple NCCs/gateways.

## Weaknesses — areas it does not do well

- **Preview maturity varies by cloud.** Azure is Public Preview (Premium plan), AWS is Private Preview (contact your account team), GCP is still in development — plan rollouts per cloud.
- **Single-AZ in preview.** No built-in multi-AZ redundancy for the AWS ENI yet.
- **REST-API-only on AWS.** No UI or Terraform support during preview complicates reproducible provisioning.
- **Tight object limits.** 2 gateways/NCC, 2 DNS resolvers/gateway, 100 destinations/gateway — large destination estates need careful consolidation.
- **`ALL_TRAFFIC` double-gating is easy to misconfigure.** Routing ≠ allowing; forgetting to add destinations to the egress network policy silently blocks traffic.
- **Does not cover provider-managed services.** S3/DynamoDB (and Azure service-endpoint traffic) bypass the gateway by design.
- **Region-locked.** Gateway, subnet, and NCC must co-locate; multi-region topologies multiply the objects to manage.
- **Serverless-only.** No value for classic-compute workloads, which already have VPC networking.
- **Billing turns on after preview.** Azure docs note billing begins on/after December 1, 2026; model the cost before it exits preview.
- **Customer owns the network correctness.** DNS resolution, routing, security-group rules, and firewall policies are on you; a misrouted subnet silently breaks connectivity.
- **Private Link still needed alongside it.** PNG does not replace per-resource Private Link; many architectures run both, adding configuration surface.
- **Troubleshooting spans two planes.** Failures can originate in Databricks routing *or* your VPC/VNet controls, making diagnosis cross-team.

---

## Sources

- [Private network gateway (AWS)](https://docs.databricks.com/aws/en/security/network/serverless-network-security/private-network-gateway)
- [Private network gateway (Azure)](https://learn.microsoft.com/en-us/azure/databricks/security/network/serverless-network-security/private-network-gateway)
- [Introducing Private Network Gateway (Databricks blog)](https://www.databricks.com/blog/introducing-private-network-gateway)
- [Network Connectivity Configurations (NCC)](https://docs.databricks.com/aws/en/security/network/serverless-network-security/serverless-firewall)
- [Serverless egress network policies](https://docs.databricks.com/aws/en/security/network/serverless-network-security/serverless-network-policies)
- [Glossary](../Glossary/glossary.md)

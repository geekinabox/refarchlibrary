# Reference Architecture Library

## Overview

This repository contains a library of **opinionated, production-grade reference architectures** for common cloud application patterns. Each architecture is built from the ground up as a fully functional codebase paired with detailed design documentation.

The intent is to provide engineering teams with **real, deployable starting points** — not abstract diagrams or slideware. Every architecture includes:

- An **OVERVIEW.md** focused on business value, target fit, and customization guidance
- An **ARCHITECTURE.md** providing a deep technical primer with Mermaid flowcharts, component breakdowns, data schemas, extension vectors, and implementation notes
- A complete **infrastructure-as-code** deployment (Terraform / Pulumi)
- Runnable **application source code** demonstrating the pattern
- **Test suites** and **validation scripts** for deployment integrity

---

## Architectures

### Azure: Cloud-Native PaaS Web App & Elastic Multi-Region Data

A globally distributed, active-active enterprise web application built entirely on Azure managed PaaS primitives. Delivers single-digit-millisecond read/write latency from every serving region with near-zero infrastructure operations overhead.

| | |
|---|---|
| **Pattern** | Stateless, event-driven request-path on Azure PaaS |
| **Key services** | Front Door Premium, App Service, Cosmos DB (multi-region write), Redis, Service Bus, Event Grid |
| **Runtime** | .NET 8.0 on Linux |
| **IaC** | Terraform 1.8 + AzureRM |
| **Use case** | Global customer portals, multi-region SaaS, partner APIs, internal LOB apps with geographic reach |

[Business Overview](architectures/azure/azurearchitecture-cloud-native-paas-web-app/OVERVIEW.md) · [Technical Architecture](architectures/azure/azurearchitecture-cloud-native-paas-web-app/ARCHITECTURE.md)

---

### AWS: Event-Driven Ingestion & Enriched Storage

An event-driven data pipeline for high-volume ingestion, enrichment, and durable storage on AWS. Designed for workloads where incoming data must be validated, transformed, enriched against reference sources, and persisted in a queryable format.

| | |
|---|---|
| **Pattern** | Event-driven ingestion pipeline with enrichment stages |
| **Key services** | *(See architecture documents for full service listing)* |
| **Runtime** | *(See architecture documents)* |
| **IaC** | *(See architecture documents)* |
| **Use case** | Log ingestion, IoT telemetry pipelines, ETL streaming, event-sourced data lakes |

[Business Overview](architectures/aws/aws-architecture-event-driven-ingestion-enriched-storage/OVERVIEW.md) · [Technical Architecture](architectures/aws/aws-architecture-event-driven-ingestion-enriched-storage/ARCHITECTURE.md)

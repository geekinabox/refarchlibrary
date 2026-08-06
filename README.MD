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

A serverless document intake and AI-enrichment pipeline that transforms raw, unstructured payloads (PDFs, scanned images, forms, invoices, medical records) into structured, validated business data. Queue-mediated backpressure decouples bursty uploads from processing, async AI job models remove Lambda timeout constraints, and human-in-the-loop routing catches low-confidence extractions before they reach systems of record.

| | |
|---|---|
| **Pattern** | Event-driven, queue-mediated document ingestion + AI enrichment |
| **Key services** | S3 (SSE-KMS), EventBridge, Lambda (Node.js/ARM64), SQS, ECS Fargate, DynamoDB, Textract, Comprehend Medical, Bedrock, Amazon A2I |
| **Runtime** | Node.js 18.x (Lambda ingress), containerized consumers on ECS Fargate (ARM64) |
| **IaC** | Terraform 1.5+ |
| **Use cases** | Insurance claims & FNOL processing, accounts payable automation, HIPAA-compliant healthcare intake, loan & mortgage origination, logistics freight documentation |

[Business Overview](architectures/aws/aws-architecture-event-driven-ingestion-enriched-storage/OVERVIEW.md) · [Technical Architecture](architectures/aws/aws-architecture-event-driven-ingestion-enriched-storage/ARCHITECTURE.md)

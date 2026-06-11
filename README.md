# MCP Server Checker for AWS TAM/SA

Daily health check and discovery tool for AWS MCP servers. Compares your local `mcp.json` config against a curated registry of available servers.

## Quick Start

```bash
# 1. Clone the repo
git clone https://github.com/Maxim-Kondratyev/mcp-checker.git
cd mcp-checker

# 2. Make the script executable
chmod +x check-mcps.sh

# 3. Run the check
./check-mcps.sh
```

## Usage

```bash
# Basic check — shows status report
./check-mcps.sh

# Auto-add missing recommended servers (added as disabled)
./check-mcps.sh --auto-add

# Use a custom config path
./check-mcps.sh --config-path /path/to/mcp.json

# Use a custom registry
./check-mcps.sh --registry /path/to/mcp-registry.json
```

## Daily Workflow

Add this alias to your `~/.zshrc` or `~/.bashrc`:

```bash
alias morning="mwinit -f && ~/path/to/mcp-checker/check-mcps.sh"
```

Then just run `morning` to authenticate and check your MCP servers in one go.

## For Peers / Colleagues

1. Clone this repo
2. Run `./check-mcps.sh` — it auto-detects your `~/.kiro/settings/mcp.json`
3. The registry file (`mcp-registry.json`) contains the curated list of servers

### Personalizing

The script uses your local `~/.kiro/settings/mcp.json` by default. No changes needed — it works out of the box for any user.

### Updating the Registry

When new MCP servers are released on [awslabs.github.io/mcp/servers](https://awslabs.github.io/mcp/servers):

1. Add the new server entry to `mcp-registry.json`
2. Set `recommended: true` if it's useful for TAM/SA roles
3. Commit and push — everyone gets the update on next `git pull`

## Requirements

- `jq` — install with `brew install jq`
- `uvx` — install via [uv](https://docs.astral.sh/uv/getting-started/installation/)

## Registry Categories

| Category | Description |
|---|---|
| core | Essential AWS access and operations |
| documentation | AWS docs and content |
| cost | Pricing, billing, cost analysis |
| observability | CloudWatch, X-Ray, monitoring |
| security | IAM, CloudTrail, Well-Architected |
| support | Support cases management |
| infrastructure | CloudFormation, CDK, Terraform |
| compute | Lambda, EC2 |
| containers | EKS, ECS |
| database | DynamoDB, RDS, Redshift |
| storage | S3 |
| ai | Bedrock, SageMaker |
| integration | Step Functions, SQS, EventBridge |
| streaming | MSK, Kinesis |
| analytics | Redshift, Glue |

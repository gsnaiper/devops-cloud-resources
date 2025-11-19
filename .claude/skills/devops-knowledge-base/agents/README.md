# Micro-Agents

This directory contains autonomous micro-agents that execute specialized tasks in parallel.

## Architecture

Each agent:
- Reads jobs from the context bus (topic: `devops-knowledge-base.jobs`)
- Processes tasks independently
- Writes results to the bus (topic: `devops-knowledge-base.results`)
- Can be run in parallel (controlled by `AGENTS_MAX` environment variable)

## Available Agents

### agent.doc-indexer.sh
Indexes all documentation files, extracts metadata, and updates the search index.

### agent.link-checker.sh
Validates external links in README files and reports broken links.

### agent.stats-collector.sh
Collects repository statistics (file counts, sizes, categories).

## Usage

Run all agents:
```bash
bash ../scripts/agents-runner.sh
```

Run single agent:
```bash
bash agent.doc-indexer.sh
```

## Creating New Agents

1. Create file: `agent.<name>.sh`
2. Make it executable: `chmod +x agent.<name>.sh`
3. Use bus interface for communication:
   ```bash
   source ../scripts/bus.sh

   # Read jobs
   read_events "devops-knowledge-base.jobs" | while read -r job; do
     # Process job
     result=$(process_job "$job")

     # Write result
     publish_event "devops-knowledge-base.results" "$result"
   done
   ```

## Configuration

Environment variables:
- `AGENTS_MAX` - Maximum parallel agents (default: 4)
- `BUS_BACKEND` - Context bus backend (json|sqlite|redis|graph)
- `FAST` - Skip heavy operations (0|1)

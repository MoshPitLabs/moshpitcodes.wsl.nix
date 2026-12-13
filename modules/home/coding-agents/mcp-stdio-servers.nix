# Stdio (local process) MCP servers shared across the coding agents.
#
# Plain data like mcp-servers.nix, but kept separate: that file is url-only and
# every agent maps it straight to a remote-server entry, while a stdio server
# needs `command`/`args` and each agent spells those differently. Each agent
# module imports this and renders it into its own format.
{ }

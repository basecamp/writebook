# Connecting an MCP server

Agents like Claude and ChatGPT can read and change books through an MCP
server: `writebook mcp serve` from the
[Writebook CLI](https://github.com/basecamp/writebook-cli). You run it on its
own host, like `mcp.example.com`.

Writebook gives agents tokens that only that server accepts, and the server
exchanges them for short-lived Writebook tokens. For that, set these on
Writebook:

- `MCP_SERVER_URL`: the server's address followed by `/mcp`, like
  `https://mcp.example.com/mcp`.
- `MCP_SERVER_SECRET`: a secret of at least 32 characters. The server needs
  the same one in `WRITEBOOK_MCP_SECRET`. Make one with `openssl rand -hex 32`.

With ONCE:

```sh
once update books.example.com \
  --env MCP_SERVER_URL=https://mcp.example.com/mcp \
  --env MCP_SERVER_SECRET=<the secret>
```

`--env` replaces the app's environment variables, so include any you already
set.

[Running the MCP server](https://github.com/basecamp/writebook-cli/blob/main/doc/mcp-server.md)
explains how to set up the server.

import { inspect } from "../sdk/index.ts";
// MCP stub: expose inspect tool over stdio JSON-RPC
process.stdin.on("data", d => {
  const req = JSON.parse(d.toString());
  if (req.method === "tools/call" && req.params?.name === "inspect")
    process.stdout.write(JSON.stringify({ jsonrpc:"2.0", id:req.id, result: inspect(req.params.arguments?.resource ?? "/") })+"\n");
});

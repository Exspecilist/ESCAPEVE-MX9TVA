import http from "node:http";
import { spawn } from "node:child_process";

const LAN_PORT = Number(process.env.PORT || 7071);
const FUNC_PORT = Number(process.env.FUNC_PORT || 7072);

// Start Azure Functions host on internal port 7072
const funcProc = spawn("func", ["start", "--port", String(FUNC_PORT), "--cors", "*"], {
  stdio: "inherit",
});

funcProc.on("exit", (code) => {
  process.exit(code ?? 0);
});

process.on("SIGINT", () => funcProc.kill("SIGINT"));
process.on("SIGTERM", () => funcProc.kill("SIGTERM"));

// Forward 0.0.0.0:7071 -> 127.0.0.1:7072 so iPhone on Wi-Fi can reach func start
const proxy = http.createServer((req, res) => {
  const proxyReq = http.request(
    {
      hostname: "127.0.0.1",
      port: FUNC_PORT,
      path: req.url,
      method: req.method,
      headers: req.headers,
    },
    (proxyRes) => {
      res.writeHead(proxyRes.statusCode || 502, proxyRes.headers);
      proxyRes.pipe(res, { end: true });
    }
  );

  proxyReq.on("error", (err) => {
    res.writeHead(502, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ error: `Azure Functions host starting or unavailable: ${err.message}` }));
  });

  req.pipe(proxyReq, { end: true });
});

proxy.listen(LAN_PORT, "0.0.0.0", () => {
  console.log(`Vinxa Azure LAN Proxy listening on http://0.0.0.0:${LAN_PORT} -> 127.0.0.1:${FUNC_PORT}`);
});

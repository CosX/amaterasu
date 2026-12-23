const { io } = require("socket.io-client");
const { KUMA_USER, KUMA_PASS, NTFY_TOPIC, KUMA_PORT } = process.env;
const socket = io(`http://127.0.0.1:${KUMA_PORT || 3001}`, { reconnection: true });
const call = (event, ...args) => new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error(`${event}: timeout`)), 20000);
    socket.emit(event, ...args, (res) => {
        clearTimeout(timer);
        if (res && res.ok === false) {
            reject(new Error(`${event}: ${res.msg}`));
        } else {
            resolve(res);
        }
    });
});

const base = {
    interval: 60, retryInterval: 60, resendInterval: 0, maxretries: 2, timeout: 20,
    method: "GET", accepted_statuscodes: ["200-299"], maxredirects: 10, ignoreTls: false,
    upsideDown: false, expiryNotification: false, active: true, conditions: [],
    kafkaProducerBrokers: [], kafkaProducerSaslOptions: { mechanism: "None" }, rabbitmqNodes: [],
};
const http = (name, url, extra = {}) => ({ ...base, type: "http", name, url, ...extra });
const dns = (name, server) => ({
    ...base, type: "dns", name, hostname: "example.com", port: 53,
    dns_resolve_server: server, dns_resolve_type: "A",
});

const monitors = [
    http("Proxmox", "https://192.168.1.2:8006", { ignoreTls: true }),
    { ...base, type: "port", name: "Homelab VM", hostname: "192.168.1.10", port: 443 },
    dns("DNS main", "192.168.1.66"),
    dns("DNS Pi", "192.168.1.58"),
    http("Home Assistant", "https://home.solgard.solutions"),
    http("ntfy", "https://ntfy.solgard.solutions/v1/health"),
    http("Blog (public)", "https://blog.solgard.solutions"),
];

(async () => {
    await new Promise((resolve) => socket.on("connect", resolve));
    if (!await new Promise((resolve) => socket.emit("needSetup", resolve))) {
        console.log("Already set up, nothing changed");
        process.exit(0);
    }
    await call("setup", KUMA_USER, KUMA_PASS);
    await call("login", { username: KUMA_USER, password: KUMA_PASS, token: "" });
    const notification = {
        name: "ntfy.sh", type: "ntfy", isDefault: true, applyExisting: false,
        ntfyserverurl: "https://ntfy.sh", ntfytopic: NTFY_TOPIC, ntfyPriority: 4,
        ntfyAuthenticationMethod: "none",
    };
    const { id } = await call("addNotification", notification, null);
    for (const monitor of monitors) {
        await call("add", { ...monitor, notificationIDList: { [id]: true } });
        console.log(`added ${monitor.name}`);
    }
    if (process.env.SEND_TEST !== "no") {
        await call("testNotification", notification);
        console.log("test notification sent");
    }
    process.exit(0);
})().catch((error) => {
    console.error(error.message);
    process.exit(1);
});

// The wallet names its own currency. A null wallet is no balance to show, never
// a balance of zero: a monthly plan has quotas in its place. Keep decimal
// strings intact for Swift.
function read(response) {
    const body = response.json;
    const invalid = { error: { parseFailed: "Invalid Anubis Router credits response" } };
    if (!body || typeof body !== "object" || Array.isArray(body)) return invalid;
    if (body.wallet === null) return { error: "noData" };

    const wallet = body.wallet;
    if (!wallet || typeof wallet !== "object" || !amount(wallet.balance)) return invalid;
    if (typeof wallet.currency !== "string" || !wallet.currency.trim()) return invalid;
    return { quotas: [{ type: "model", name: "Credits", left: { money: wallet.balance, currency: wallet.currency } }] };
}

function amount(value) {
    if (typeof value === "number") return isFinite(value);
    return typeof value === "string" && isFinite(Number(value)) && /^[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?$/.test(value);
}

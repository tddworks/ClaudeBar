function read(response) {
    const json = response.json;
    if (!json || typeof json !== 'object') return {error: {parseFailed: 'Failed to parse Copilot API response'}};
    const plan = typeof json.copilot_plan === 'string' ? json.copilot_plan : null;
    const premium = json.quota_snapshots && json.quota_snapshots.premium_interactions;
    const account = typeof json.login === 'string' && json.login ? {email: json.login} : undefined;
    if (!premium) return {quotas: [], plan, account};

    const reset = Date.parse(json.quota_reset_date_utc || json.quota_reset_date || '');
    const entitlement = Number(premium.entitlement) || 0;
    const remaining = Number(premium.remaining) || 0;
    const percent = premium.unlimited === true ? null
        : typeof premium.percent_remaining === 'number' ? premium.percent_remaining
        : entitlement > 0 ? remaining / entitlement * 100 : null;
    // No limit to measure against: the credits used, and no made-up 100% (the Left law).
    if (percent == null) return {quotas: [], notes: creditsUsed(premium.credits_used, reset), plan, account};

    const quota = {type: 'time', name: 'Monthly', percentRemaining: Math.max(0, Math.min(100, percent)),
                   resetText: Math.max(0, entitlement - remaining) + '/' + entitlement + ' AI credits'};
    // The month that ends on GitHub's reset date — its real length.
    if (Number.isFinite(reset)) {
        const end = new Date(reset);
        const start = Date.UTC(end.getUTCFullYear(), end.getUTCMonth() - 1, end.getUTCDate(), end.getUTCHours(), end.getUTCMinutes(), end.getUTCSeconds());
        quota.resetsAt = reset / 1000;
        quota.windowSeconds = (reset - start) / 1000;
    }
    return {quotas: [quota], plan, account};
}

// Nothing when GitHub sends no count: unknown never reads as zero.
function creditsUsed(used, reset) {
    if (typeof used !== 'number' || used < 0) return [];
    const note = {label: 'Monthly', text: String(Math.round(used)).replace(/\B(?=(\d{3})+$)/g, ','), unit: 'AI credits used'};
    if (Number.isFinite(reset)) note.resetsAt = reset / 1000;
    return [note];
}

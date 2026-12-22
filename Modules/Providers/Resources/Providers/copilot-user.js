function read(response) {
    const json = response.json;
    if (!json || typeof json !== 'object') return {error: {parseFailed: 'Failed to parse Copilot API response'}};
    const plan = typeof json.copilot_plan === 'string' ? json.copilot_plan : null;
    const premium = json.quota_snapshots && json.quota_snapshots.premium_interactions;
    // Unlimited, or no AI-credits quota at all: no made-up 100% (the Left law).
    // When GitHub reports credits_used on an unlimited seat (e.g. token-based
    // billing Business seats), show the credits used as a note instead of empty.
    const account = typeof json.login === 'string' && json.login ? {email: json.login} : undefined;
    if (!premium) return {quotas: [], plan, account};
    if (premium.unlimited === true) {
        const notes = creditsUsedNote(premium);
        return notes ? {quotas: [], notes, plan, account} : {quotas: [], plan, account};
    }

    const entitlement = Number(premium.entitlement) || 0;
    const remaining = Number(premium.remaining) || 0;
    const percent = typeof premium.percent_remaining === 'number' ? premium.percent_remaining
        : entitlement > 0 ? remaining / entitlement * 100 : null;
    if (percent == null) {
        const notes = creditsUsedNote(premium);
        return notes ? {quotas: [], notes, plan, account} : {quotas: [], plan, account};
    }

    const quota = {type: 'time', name: 'Monthly', percentRemaining: Math.max(0, Math.min(100, percent)),
                   resetText: Math.max(0, entitlement - remaining) + '/' + entitlement + ' AI credits'};
    // The month that ends on GitHub's reset date — its real length.
    const reset = Date.parse(json.quota_reset_date_utc || json.quota_reset_date || '');
    if (Number.isFinite(reset)) {
        const end = new Date(reset);
        const start = Date.UTC(end.getUTCFullYear(), end.getUTCMonth() - 1, end.getUTCDate(), end.getUTCHours(), end.getUTCMinutes(), end.getUTCSeconds());
        quota.resetsAt = reset / 1000;
        quota.windowSeconds = (reset - start) / 1000;
    }
    return {quotas: [quota], plan, account};
}

function creditsUsedNote(premium) {
    if (typeof premium.credits_used !== 'number' || !Number.isFinite(premium.credits_used) || premium.credits_used < 0) {
        return null;
    }
    const rounded = String(Math.round(premium.credits_used));
    const formatted = rounded.replace(/\B(?=(\d{3})+(?!\d))/g, ',');
    return [{label: 'Monthly', text: formatted, unit: 'AI credits used'}];
}

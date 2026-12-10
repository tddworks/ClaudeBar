// Z.ai's usage monitor — the whole answer, read into records
// (daily-usage design §9). The series is columns: `x_time` labels beside
// each model's `tokensUsage`. An hour's label carries a `:`, a day's is a
// bare date; the grain is what the vendor wrote. A bucket with no tokens is
// no record, and a refused answer is thrown, never an empty list.
function read(answer) {
    const data = answer && answer.data;
    if (!data || answer.success === false || !Array.isArray(data.x_time)) throw new Error("Invalid usage answer");
    const records = [];
    for (const row of data.modelDataList || []) {
        (row.tokensUsage || []).forEach(function (tokens, i) {
            const label = data.x_time[i];
            if (!label || !tokens) return;
            const hourly = label.indexOf(":") > 0;
            const record = { id: label + "#" + row.modelName, model: row.modelName, tokens: { total: tokens } };
            if (hourly) { record.at = label; record.grain = "hour"; } else { record.day = label; record.grain = "day"; }
            records.push(record);
        });
    }
    return records;
}

const std = @import("std");
const zx = @import("zx");

pub const Share = struct { label: []const u8, value: f64, pct: f64 };

pub const Concentration = struct {
    positions: []const Share,
    currencies: []const Share,
    institutions: []const Share,
};

/// The largest `limit` of each, as shares of active assets.
pub fn load(arena: std.mem.Allocator, limit: usize) !Concentration {
    const Row = struct { kind: []const u8, label: []const u8, value: f64, total: f64 };
    const rows = try zx.db.rows(arena, Row,
        \\WITH valued AS (
        \\  SELECT a.id, a.name, a.broker, a.institution, UPPER(a.currency) AS currency,
        \\    a.net_liquidation / rate.per_usd AS value_usd, a.cash / rate.per_usd AS cash_usd,
        \\    EXISTS (SELECT 1 FROM holdings h WHERE h.account_id = a.id AND h.market_value_base > 0.005) AS has_holdings,
        \\    EXISTS (SELECT 1 FROM cash_balances c WHERE c.account_id = a.id) AS has_cash
        \\  FROM accounts a
        \\  JOIN (
        \\    SELECT a.id, CASE WHEN UPPER(a.currency) = 'USD' THEN 1 ELSE COALESCE(NULLIF(fx.rate, 0), 1) END AS per_usd
        \\    FROM accounts a LEFT JOIN fx_rates fx ON fx.currency = UPPER(a.currency)
        \\  ) rate ON rate.id = a.id
        \\  LEFT JOIN account_types t ON t.id = a.account_type
        \\  WHERE COALESCE(a.stale, 0) = 0 AND COALESCE(t.liability, 0) = 0
        \\),
        \\parts AS (
        \\  SELECT 'position' AS kind, h.symbol AS label, h.market_value_base AS value
        \\  FROM holdings h JOIN valued v ON v.id = h.account_id
        \\  UNION ALL
        \\  SELECT 'currency', UPPER(h.currency), h.market_value_base
        \\  FROM holdings h JOIN valued v ON v.id = h.account_id
        \\  UNION ALL
        \\  SELECT 'currency', UPPER(c.currency), c.amount_base
        \\  FROM cash_balances c JOIN valued v ON v.id = c.account_id
        \\  UNION ALL
        \\  SELECT 'currency', currency, CASE WHEN has_holdings THEN cash_usd ELSE value_usd END
        \\  FROM valued WHERE NOT has_cash
        \\  UNION ALL
        \\  SELECT 'institution',
        \\    CASE WHEN institution <> '' THEN institution WHEN broker = 'manual' THEN name ELSE UPPER(broker) END,
        \\    value_usd
        \\  FROM valued
        \\)
        \\SELECT kind, label, SUM(value) AS value,
        \\  (SELECT COALESCE(SUM(value_usd), 0) FROM valued) AS total
        \\FROM parts GROUP BY kind, label HAVING SUM(value) > 0.005
        \\ORDER BY value DESC, label
    , .{});

    var out: [3]std.ArrayList(Share) = @splat(.empty);
    for (rows) |r| {
        const list = &out[if (std.mem.eql(u8, r.kind, "position")) 0 else if (std.mem.eql(u8, r.kind, "currency")) 1 else 2];
        if (list.items.len >= limit) continue;
        try list.append(arena, .{ .label = r.label, .value = r.value, .pct = if (r.total > 0) r.value * 100 / r.total else 0 });
    }
    return .{ .positions = out[0].items, .currencies = out[1].items, .institutions = out[2].items };
}

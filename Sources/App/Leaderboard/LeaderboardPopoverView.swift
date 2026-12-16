import SwiftUI
import DataSources
import Providers
import Monitoring
import Leaderboard

/// The popover's *LEADERBOARD* tab: join with a username, or see your rank.
struct LeaderboardPopoverView: View {
    let leaderboard: AppLeaderboard
    let monitor: QuotaMonitor

    var body: some View {
        if leaderboard.membership.isJoined {
            LeaderboardStandingsView(leaderboard: leaderboard, monitor: monitor)
        } else {
            LeaderboardJoinView(leaderboard: leaderboard, monitor: monitor) {
                withAnimation(.easeInOut(duration: 0.2)) { leaderboard.turnOff() }
            }
        }
    }
}

/// A provider's name as ClaudeBar shows it, from its id.
@MainActor
func leaderboardProviderName(_ id: String, in monitor: QuotaMonitor) -> String {
    monitor.providers.provider(id: id)?.name ?? id.capitalized
}

/// A card in the current theme.
struct LeaderboardCard<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface(.card)
    }
}

struct CardLabel: View {
    let text: String
    @Environment(\.appTheme) private var theme

    var body: some View {
        Text(text)
            .font(theme.font(size: 10, weight: .bold))
            .tracking(1)
            .foregroundStyle(theme.textSecondary)
    }
}

// MARK: - Join

struct LeaderboardJoinView: View {
    let leaderboard: AppLeaderboard
    let monitor: QuotaMonitor
    /// *Not for me · hide Leaderboard*, under the form: only in the popover,
    /// since Settings has its own switch.
    var onHide: (() -> Void)?

    @Environment(\.appTheme) private var theme
    @State private var name = ""
    @State private var sharing: Set<String> = []
    @State private var error: String?
    @State private var isJoining = false
    @State private var showPayload = false
    @State private var preview: [DailyTokens] = []
    @State private var sharesCountry = false
    @State private var linkPlatform: ProfileLink.Platform?
    @State private var linkHandle = ""

    /// A platform picked with a handle that breaks its rules: fix it or pick None.
    private var linkIsInvalid: Bool {
        guard let linkPlatform, !linkHandle.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        return ProfileLink.typed(linkHandle, on: linkPlatform) == nil
    }

    private var username: Username? { Username(name) }

    /// The body of `PUT /usage` for today, as the client encodes it.
    private var payload: String {
        let today = DailyTokens.day(of: Date())
        let rows = preview.map { day in
            "    {\"provider\": \"\(day.provider)\", \"day\": \"\(day.day)\",\n     \"input\": \(day.input), \"output\": \(day.output), \"cacheWrite\": \(day.cacheWrite),\n     \"cacheRead\": \(day.cacheRead), \"unsplit\": \(day.unsplit)}"
        }
        let body = "PUT /usage\n{\n  \"today\": \"\(today)\",\n  \"days\": [\n\(rows.isEmpty ? "    (no tokens today yet)" : rows.joined(separator: ",\n"))\n  ]\n}"
        return body + (sharesCountry
            ? "\n\n+ the server keeps your country, from where\n  your requests come from — never sent by this Mac"
            : "")
    }
    private var shareable: [String] { leaderboard.membership.shareableProviders.sorted() }

    private var hint: (text: String, color: Color) {
        if name.isEmpty { return ("3–20 letters, numbers, - or _. Shown publicly.", theme.textTertiary) }
        if username == nil { return ("Use 3–20 letters, numbers, - or _.", theme.statusCritical) }
        return ("Shown publicly as @\(name)", theme.statusHealthy)
    }

    /// Asking to be added to a member, from *Already a member? Add this Mac*.
    private var isAddingThisMac: Bool {
        leaderboard.request != nil || leaderboard.requestFailure != nil || leaderboard.isAskingForCode
    }

    var body: some View {
        if isAddingThisMac {
            LeaderboardAddThisMacView(leaderboard: leaderboard, monitor: monitor)
        } else {
            form
        }
    }

    private var form: some View {
        VStack(spacing: 12) {
            if let by = leaderboard.membership.removedBy {
                LeaderboardCard {
                    Text("\(by.label) removed this Mac from your leaderboard devices. Join again, or add this Mac to a member.")
                        .font(theme.font(size: 11, weight: .semibold))
                        .foregroundStyle(theme.statusWarning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            LeaderboardCard {
                CardLabel(text: "JOIN THE BOARD")
                Text("Rank your token usage against other ClaudeBar users")
                    .font(theme.font(size: 15, weight: .bold))
                    .foregroundStyle(theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            LeaderboardCard {
                CardLabel(text: "USERNAME")
                HStack(spacing: 4) {
                    Text("@").foregroundStyle(theme.textTertiary)
                    TextField("", text: $name, prompt: Text("pick-a-name").foregroundStyle(theme.textTertiary))
                        .textFieldStyle(.plain)
                        .autocorrectionDisabled()
                        .accessibilityLabel("Username")
                }
                .font(theme.font(size: 13, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8).fill(theme.glassBackground)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.glassBorder, lineWidth: theme.cardBorderWidth)))
                Text(hint.text)
                    .font(theme.font(size: 11, weight: .medium))
                    .foregroundStyle(hint.color)

                CardLabel(text: "SHARE TOKENS FROM").padding(.top, 4)
                if shareable.isEmpty {
                    Text("No provider on this Mac keeps token logs yet. Claude, Codex, Mistral, Oh My Pi and OpenCode do.")
                        .font(theme.font(size: 11))
                        .foregroundStyle(theme.textTertiary)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(shareable, id: \.self) { id in
                            ProviderPill(providerId: id, providerName: leaderboardProviderName(id, in: monitor),
                                         isSelected: sharing.contains(id), hasData: true) {
                                if sharing.contains(id) { sharing.remove(id) } else { sharing.insert(id) }
                            }
                            .accessibilityAddTraits(sharing.contains(id) ? .isSelected : [])
                        }
                    }
                    .padding(4)
                }

                CardLabel(text: "PROFILE LINK (OPTIONAL)").padding(.top, 4)
                ProfileLinkField(platform: $linkPlatform, handle: $linkHandle, offersNone: true)

                CardLabel(text: "THE GLOBE").padding(.top, 4)
                ProviderPill(providerId: "globe", providerName: "Also show my country on the globe", isSelected: sharesCountry,
                             hasData: true, symbol: "globe.europe.africa.fill") { sharesCountry.toggle() }
                    .accessibilityAddTraits(sharesCountry ? .isSelected : [])
                    .padding(.horizontal, 4)
                Text("Only your country, counted with others, never your city or IP. Off unless you tick it.")
                    .font(theme.font(size: 11))
                    .foregroundStyle(theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)

                DisclosureGroup("Exactly what gets uploaded", isExpanded: $showPayload) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Signed as @\(username?.value ?? "you"), hourly. This is today; the first upload sends each of the last 30 days the same way. Nothing else leaves this Mac.")
                            .font(theme.font(size: 11))
                            .foregroundStyle(theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(payload)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(theme.textPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(theme.glassBorder, style: StrokeStyle(lineWidth: max(1, theme.cardBorderWidth * 0.7), dash: [5, 4]))
                            )
                    }
                    .padding(.top, 6)
                }
                .font(theme.font(size: 12, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .task(id: showPayload ? sharing : []) {
                    if showPayload { preview = await leaderboard.preview(sharing: sharing) }
                }

                if let error {
                    Text(error)
                        .font(theme.font(size: 11, weight: .semibold))
                        .foregroundStyle(theme.statusCritical)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button {
                    Task { await join() }
                } label: {
                    Text(isJoining ? "Joining…" : sharing.isEmpty ? "Pick at least one provider" : "Join leaderboard")
                        .font(theme.font(size: 13, weight: .bold))
                        .foregroundStyle(theme.textOnStatus)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .contentShape(RoundedRectangle(cornerRadius: theme.pillCornerRadius))
                }
                .buttonStyle(.plain)
                // The one main action: a pill that is on.
                .surface(.pill, selected: true)
                .disabled(username == nil || sharing.isEmpty || isJoining || linkIsInvalid)
                .opacity(username == nil || sharing.isEmpty ? 0.5 : 1)

                Button {
                    Task { await leaderboard.requestToJoin() }
                } label: {
                    Text("Already a member? Add this Mac")
                        .font(theme.font(size: 11, weight: .semibold))
                        .underline()
                        .foregroundStyle(theme.textPrimary)
                        .padding(.vertical, 2)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .disabled(isJoining)
                .help("Show a code to type on a Mac that's already on the leaderboard")
            }
            if let onHide {
                Button(action: onHide) {
                    Text("Not for me · hide Leaderboard")
                        .font(theme.font(size: 11, weight: .semibold))
                        .underline()
                        .foregroundStyle(theme.textSecondary)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .help("Hides the Leaderboard tab. Turn it back on in Settings → Leaderboard.")
            }
        }
        .onAppear {
            if sharing.isEmpty { sharing = Set(shareable) }
        }
    }

    private func join() async {
        guard let username else { return }
        isJoining = true
        defer { isJoining = false }
        do {
            try await leaderboard.join(as: username, sharing: sharing, sharesCountry: sharesCountry,
                                       link: linkPlatform.flatMap { ProfileLink.typed(linkHandle, on: $0) })
            error = nil
        } catch {
            self.error = (error as? LeaderboardError)?.errorDescription ?? error.localizedDescription
        }
    }
}

// MARK: - Standings

extension BoardPeriod: Identifiable {
    public var id: String { rawValue }
}

struct LeaderboardStandingsView: View {
    let leaderboard: AppLeaderboard
    let monitor: QuotaMonitor

    @Environment(\.appTheme) private var theme
    @State private var globe: GlobeSummary?
    @State private var settings = AppSettings.shared

    /// The board you're looking at, kept by `AppLeaderboard` with its last
    /// answer, so a rebuilt tab draws it at once.
    private var board: Board { leaderboard.board }
    private var membership: LeaderboardMembership { leaderboard.membership }
    private var members: [Board.Member] { board.members ?? [] }
    private var you: Board.Member? { board.you }
    /// Never read yet: the tab says so, never that no one is on it.
    private var isLoading: Bool { board.members == nil && board.failure == nil }

    /// Read again for another board, and after each upload.
    private struct Read: Equatable {
        let board: ObjectIdentifier
        let lastUpload: Date?
    }

    var body: some View {
        VStack(spacing: 12) {
            if membership.holdsCopiedKey {
                LeaderboardCard { LeaderboardCopiedKeyView(leaderboard: leaderboard) }
            }
            if let answered = leaderboard.copyAnswered {
                LeaderboardCard {
                    HStack(alignment: .top, spacing: 8) {
                        Text(answered)
                            .font(theme.font(size: 11, weight: .semibold))
                            .foregroundStyle(theme.statusHealthy)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button { leaderboard.dismissCopyAnswered() } label: {
                            Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(theme.textTertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Dismiss")
                    }
                }
            }
            if let added = membership.addedDevices.first {
                LeaderboardDeviceAddedCard(leaderboard: leaderboard, device: added)
            }
            rankCard
            if membership.showsGlobeHint { globeHint }
            boardCard
            globeLine
            footer
        }
        .task(id: Read(board: ObjectIdentifier(board), lastUpload: membership.lastUpload)) { await board.read() }
        .task { globe = try? await leaderboard.globe() }
        .onDisappear { leaderboard.closeTurnOffMenu() }
    }

    // MARK: The globe

    /// The one-time *NEW* card: offers the globe to members who haven't
    /// opted in, until they turn it on or dismiss it.
    private var globeHint: some View {
        LeaderboardCard {
            HStack(alignment: .top, spacing: 10) {
                Text("NEW")
                    .font(theme.font(size: 9, weight: .heavy))
                    .foregroundStyle(theme.textOnStatus)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(theme.accentPrimary))
                VStack(alignment: .leading, spacing: 4) {
                    Text("🌍 Put your country on the globe")
                        .font(theme.font(size: 13, weight: .bold))
                        .foregroundStyle(theme.textPrimary)
                    Text("Only your country, from where your requests come from, counted with others. Never your city or IP.")
                        .font(theme.font(size: 11))
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button { membership.dismissGlobeHint() } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(theme.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss")
            }
            HStack(spacing: 8) {
                Button { Task { try? await membership.setSharesCountry(true) } } label: {
                    Label("Turn on", systemImage: "globe.europe.africa.fill")
                        .font(theme.font(size: 11, weight: .bold))
                        .foregroundStyle(theme.textOnStatus)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Capsule().fill(theme.accentGradient))
                }
                .buttonStyle(.plain)
                Link("See the globe", destination: leaderboard.globePage)
                    .font(theme.font(size: 11, weight: .semibold))
            }
        }
    }

    /// *🌍 MEMBERS IN N COUNTRIES* — links to the globe on the web board; for
    /// members on it, says so, with the country kept and a way off.
    @ViewBuilder
    private var globeLine: some View {
        HStack(spacing: 6) {
            Link(destination: leaderboard.globePage) {
                HStack(spacing: 6) {
                    Text("🌍")
                    Text(globeText)
                        .font(theme.font(size: 11, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(2)
                    Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.textTertiary)
                }
            }
            .buttonStyle(.plain)
            if membership.sharesCountry, membership.country != nil {
                PrivacyEyeBadge(isHidden: $settings.hideLeaderboardCountry, what: "your globe country")
            }
            Spacer(minLength: 4)
            Button { leaderboard.toggleTurnOffMenu() } label: {
                HStack(spacing: 3) {
                    Text("Turn off")
                    Image(systemName: "chevron.down").font(.system(size: 7, weight: .heavy))
                }
                .font(theme.font(size: 11, weight: .bold))
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 9).padding(.vertical, 3)
                .background(Capsule().fill(leaderboard.showsTurnOffMenu ? theme.accentPrimary.opacity(0.18) : .clear))
                .overlay(Capsule().stroke(theme.glassBorder, lineWidth: max(1, theme.cardBorderWidth * 0.6)))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .anchorPreference(key: TurnOffAnchorKey.self, value: .bounds) { $0 }
            .help("Take your country off the globe, pause the Leaderboard, or leave")
        }
        .padding(.horizontal, 4)
    }

    private var globeText: String {
        let count = globe?.countryCount ?? 0
        let countries = count == 0 ? "See where ClaudeBar is used" : count == 1 ? "Members in 1 country" : "Members in \(count) countries"
        guard membership.sharesCountry else { return count == 0 ? countries : countries + " · see the globe" }
        let me = membership.country.map { "You're on the globe as \(leaderboardCountryLabel($0, hidden: settings.hideLeaderboardCountry))" }
            ?? "You're on the globe"
        return count == 0 ? me : "\(me) · \(countries)"
    }

    // MARK: Your rank

    private var rankCard: some View {
        LeaderboardCard {
            HStack(alignment: .firstTextBaseline) {
                CardLabel(text: (["YOUR RANK", board.period.label] + [board.provider.map { leaderboardProviderName($0, in: monitor) }].compactMap { $0 })
                    .joined(separator: " · ").uppercased())
                Spacer()
                if let card = RankCard(you: you, period: board.period, provider: board.provider, board: members) {
                    Button { leaderboard.share(card) } label: {
                        Label("Share", systemImage: "arrow.up.right")
                            .font(theme.font(size: 11, weight: .bold))
                            .foregroundStyle(theme.textPrimary)
                            .padding(.horizontal, 9).padding(.vertical, 3)
                            .background(Capsule().fill(theme.glassBackground))
                            .overlay(Capsule().stroke(theme.glassBorder, lineWidth: max(1, theme.cardBorderWidth * 0.6)))
                    }
                    .buttonStyle(.plain)
                    .help("Share your rank as an image")
                }
            }
            YourRankLine(you: you,
                         name: membership.username.map { leaderboardName($0.value, hidden: settings.hideLeaderboardName) } ?? "",
                         hidesName: $settings.hideLeaderboardName,
                         tokensLine: tokensLine, gapLine: gapLine, monitor: monitor)
        }
    }

    /// Your tokens on this board; nothing claimed before the server has answered for it.
    private var tokensLine: String {
        guard board.members != nil else { return isLoading ? "Loading…" : "–" }
        return "\(Self.tokens(you?.total ?? 0)) tokens"
    }

    /// How far to the place above, or how far ahead of the one below.
    private var gapLine: String? {
        guard let me = you else { return nil }
        if me.rank > 1, let above = members.first(where: { $0.rank == me.rank - 1 }) {
            return "\(Self.tokens(above.total - me.total)) behind #\(above.rank)"
        }
        if me.rank == 1, let next = members.first(where: { $0.rank == 2 }) {
            return "\(Self.tokens(me.total - next.total)) ahead of #2"
        }
        return me.rank == 1 ? "Top of the board" : nil
    }

    // MARK: The board

    private var boardCard: some View {
        LeaderboardBoardCard(
            members: members, you: you, myUsername: membership.username?.value,
            hidesMyName: settings.hideLeaderboardName, failure: board.failure?.errorDescription, isLoading: isLoading,
            period: Binding(get: { board.period }, set: { leaderboard.pick(period: $0, provider: board.provider) }),
            provider: Binding(get: { board.provider }, set: { leaderboard.pick(period: board.period, provider: $0) }),
            sharedProviders: membership.sharing.sorted().map { ($0, leaderboardProviderName($0, in: monitor)) })
    }

    // MARK: Footer

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let refused = leaderboardRefusedLine(membership.refused, monitor: monitor) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10, weight: .semibold))
                    Text(refused)
                        .font(theme.font(size: 11, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(theme.statusWarning)
                .padding(.horizontal, 4)
            }
            statusLine
        }
    }

    private var statusLine: some View {
        HStack(spacing: 8) {
            Image(systemName: isWarning ? "exclamationmark.triangle.fill" : "arrow.triangle.2.circlepath")
                .font(.system(size: 10, weight: .semibold))
            Text(status)
                .font(theme.font(size: 11, weight: .medium))
                .lineLimit(2)
            Spacer(minLength: 8)
            Link(destination: leaderboard.boardPage) {
                Label("Full board", systemImage: "arrow.up.right")
                    .font(theme.font(size: 11, weight: .bold))
                    .foregroundStyle(theme.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(theme.glassBackground))
                    .overlay(Capsule().stroke(theme.glassBorder, lineWidth: theme.cardBorderWidth))
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(isWarning ? theme.statusWarning : theme.textTertiary)
        .padding(.horizontal, 4)
    }

    /// Uploads stopped, for a failure or for a copied key waiting for an answer.
    private var isWarning: Bool { membership.holdsCopiedKey || leaderboard.uploader.lastError != nil }

    private var status: String {
        if membership.holdsCopiedKey { return "Not uploading: this Mac has a copy of another Mac's key. Answer above." }
        if let error = leaderboard.uploader.lastError { return "Upload failed: \(error.errorDescription ?? "")" }
        if leaderboard.uploader.isUploading { return "Uploading…" }
        guard let last = membership.lastUpload else { return "Waiting for the first upload" }
        return "Uploaded \(last.formatted(.relative(presentation: .named))) · hourly"
    }

    static func tokens(_ count: Int) -> String {
        switch count {
        case 1_000_000_000...: String(format: "%.2fB", Double(count) / 1e9)
        case 1_000_000...: String(format: "%.1fM", Double(count) / 1e6)
        case 1_000...: String(format: "%.1fK", Double(count) / 1e3)
        default: "\(count)"
        }
    }
}

/// *Your rank*'s big line: your place, your name with its eye, your tokens
/// and the gap to the place above, and *YOUR MIX* beside them. The rank reads
/// whole on one line, "#122" as much as "#7": the lines beside it give way,
/// the name cut short and the other two shrunk a little.
struct YourRankLine: View {
    /// You on this board, when ranked.
    let you: Board.Member?
    /// Your username as the popover prints it, masked when hidden.
    let name: String
    /// The eye beside your name: hides it on screen.
    @Binding var hidesName: Bool
    let tokensLine: String
    let gapLine: String?
    let monitor: QuotaMonitor

    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            OutlinedNumber(text: you.map { "#\($0.rank)" } ?? "–", size: 42, color: theme.accentPrimary)
                .lineLimit(1).fixedSize()
                .accessibilityLabel(you.map { "Rank \($0.rank)" } ?? "Not ranked yet")
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(theme.font(size: 15, weight: .bold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    // Like every eye in the popover: masks the text beside it on screen.
                    PrivacyEyeBadge(isHidden: $hidesName, what: "your username")
                }
                Text(tokensLine)
                    .font(theme.font(size: 12, weight: .semibold))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                if let gap = gapLine {
                    Text(gap)
                        .font(theme.font(size: 11, weight: .medium))
                        .foregroundStyle(theme.textTertiary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .layoutPriority(1)
            // The stack's spacing still keeps the columns apart.
            Spacer(minLength: 0)
            if let you, !you.byProvider.isEmpty {
                YourMix(byProvider: you.byProvider, monitor: monitor)
                    .frame(width: 112)
            }
        }
    }
}

/// *YOUR MIX* — what your tokens were spent on: a stacked bar in each
/// provider's own colour, and the three largest shares.
private struct YourMix: View {
    let byProvider: [String: Int]
    let monitor: QuotaMonitor

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    private var parts: [(id: String, share: Double)] {
        let total = Double(max(1, byProvider.values.reduce(0, +)))
        return byProvider.sorted { $0.value > $1.value }.map { ($0.key, Double($0.value) / total) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("YOUR MIX")
                .font(theme.font(size: 9, weight: .bold))
                .tracking(1)
                .foregroundStyle(theme.textTertiary)
            GeometryReader { geo in
                HStack(spacing: 0) {
                    ForEach(parts, id: \.id) { part in
                        Rectangle()
                            .fill(color(part.id))
                            .frame(width: geo.size.width * part.share)
                    }
                }
                .clipShape(Capsule())
                .overlay(Capsule().stroke(theme.glassBorder, lineWidth: max(1, theme.cardBorderWidth * 0.6)))
            }
            .frame(height: 8)
            ForEach(parts.prefix(3), id: \.id) { part in
                HStack(spacing: 5) {
                    Circle().fill(color(part.id)).frame(width: 6, height: 6)
                    Text(leaderboardProviderName(part.id, in: monitor))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text("\(Int((part.share * 100).rounded()))%")
                        .fixedSize()
                }
                .font(theme.font(size: 10, weight: .semibold))
                .foregroundStyle(theme.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func color(_ id: String) -> Color {
        ProviderVisualIdentityLookup.color(for: id, scheme: colorScheme)
    }
}

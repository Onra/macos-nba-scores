import NBAKit
import SwiftUI

/// The sum of a player's contracts, as one bar: what he has earned, full, and what is to come, faded.
struct EarningsCard: View {
    let earnings: Earnings
    /// What the league's contracts need said: the NFL's are not all guaranteed.
    var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Caption(earnings.from == earnings.through ? "Contracts · \(earnings.from)" : "Contracts · \(earnings.from) to \(earnings.through)")
                Spacer(minLength: 8)
                Text(Format.money(earnings.total)).font(.title3.weight(.bold)).monospacedDigit()
            }
            GeometryReader { geometry in
                let gap: CGFloat = earnings.earned > 0 && earnings.toCome > 0 ? 3 : 0
                HStack(spacing: gap) {
                    if earnings.earned > 0 {
                        Rectangle().fill(.tint)
                            .frame(width: earnings.toCome > 0 ? max(4, (geometry.size.width - gap) * earnings.share) : nil)
                    }
                    if earnings.toCome > 0 { Rectangle().fill(.tint.opacity(0.3)) }
                }
            }
            .frame(height: 10)
            .clipShape(.capsule)
            HStack(alignment: .top) {
                part("Earned", earnings.earned, opacity: 1)
                Spacer(minLength: 8)
                if earnings.toCome > 0 { part("To come", earnings.toCome, opacity: 0.3, trailing: true) }
            }
            if earnings.toCome > 0 {
                Text(footnote).font(.caption2).foregroundStyle(.tertiary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
    }

    private var footnote: String {
        var parts = ["The season being played is split by the share of it already played."]
        if earnings.options { parts.append("The seasons on an option are counted.") }
        if !note.isEmpty { parts.append(note) }
        return parts.joined(separator: " ")
    }

    private func part(_ label: String, _ amount: Int, opacity: Double, trailing: Bool = false) -> some View {
        VStack(alignment: trailing ? .trailing : .leading, spacing: 2) {
            HStack(spacing: 5) {
                Circle().fill(.tint.opacity(opacity)).frame(width: 8, height: 8)
                Text(label).font(.caption).foregroundStyle(.secondary)
            }
            Text(amount > 0 ? Format.money(amount) : "$0").font(.headline).monospacedDigit()
        }
    }
}

/// Where a player stands for the NBA's awards: the 82 games of the season as one bar, with the 65 he needs
/// marked on it. His games that count fill it from the left, the games gone by without him eat it from
/// the right: he is out once they pass the mark.
struct EligibilityCard: View {
    let eligibility: AwardEligibility

    private var color: Color {
        switch eligibility.status {
        case .eligible: .green
        case .open: eligibility.spare <= 5 ? .orange : .green
        case .out: .red
        }
    }

    private var title: String {
        switch eligibility.status {
        case .eligible: "Eligible for the awards"
        case .open: eligibility.spare <= 5 ? "Awards at risk" : "On track for the awards"
        case .out: "Out of the awards"
        }
    }

    private var symbol: String {
        switch eligibility.status {
        case .eligible: "checkmark.seal.fill"
        case .open: eligibility.spare <= 5 ? "exclamationmark.triangle.fill" : "seal"
        case .out: "xmark.seal.fill"
        }
    }

    private var detail: String {
        let needed = AwardEligibility.needed
        switch eligibility.status {
        case .eligible: return "The \(needed) games are played."
        case .open:
            let spare = eligibility.spare
            return spare == 0 ? "He cannot miss another game." : "He can still miss \(spare) game\(spare > 1 ? "s" : "")."
        case .out: return "\(eligibility.reach) games at most, of the \(needed) asked for."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: symbol).foregroundStyle(color)
                Text(title).font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                Text("\(Text("\(eligibility.counted)").font(.title3.weight(.bold))) \(Text("/ \(AwardEligibility.needed)").font(.subheadline).foregroundStyle(.secondary))")
                    .monospacedDigit()
            }
            bar
            HStack(spacing: 12) {
                legend(color, "\(eligibility.counted) counted")
                legend(Color.secondary.opacity(0.25), "\(eligibility.left) to play")
                if eligibility.missed > 0 { legend(.red.opacity(0.55), "\(eligibility.missed) missed") }
            }
            Text(detail + " MVP, Defensive Player, Most Improved, All-NBA and All-Defensive ask for \(AwardEligibility.needed) games of 20 minutes; two of 15 to 19 count."
                 + (eligibility.short > 0 ? " \(eligibility.short) of his games \(eligibility.short > 1 ? "were" : "was") too short." : ""))
                .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    private var bar: some View {
        GeometryReader { geometry in
            let unit = geometry.size.width / CGFloat(AwardEligibility.season)
            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    Rectangle().fill(color).frame(width: unit * CGFloat(min(eligibility.counted, AwardEligibility.season)))
                    Rectangle().fill(Color.secondary.opacity(0.25))
                    Rectangle().fill(.red.opacity(0.55)).frame(width: unit * CGFloat(eligibility.missed))
                }
                .frame(height: 10)
                .clipShape(.capsule)
                // The mark of the 65 games.
                Rectangle().fill(.primary)
                    .frame(width: 2, height: 18)
                    .offset(x: unit * CGFloat(AwardEligibility.needed) - 1)
            }
            .frame(height: 18)
        }
        .frame(height: 18)
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).font(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
        }
    }
}

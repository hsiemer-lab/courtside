import ActivityKit
import SwiftUI
import WidgetKit
import CourtsideCore

struct GameLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GameActivityAttributes.self) { context in
            LockScreenView(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(WidgetTheme.arena)
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "courtside://game/\(context.attributes.gameId)"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(spacing: 2) {
                        TeamLogo(file: context.attributes.homeLogo, fallback: context.attributes.homeShortName, size: 36)
                        Text(context.attributes.homeShortName).font(.caption2.weight(.bold)).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(spacing: 2) {
                        TeamLogo(file: context.attributes.awayLogo, fallback: context.attributes.awayShortName, size: 36)
                        Text(context.attributes.awayShortName).font(.caption2.weight(.bold)).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text("\(context.state.homeScore) : \(context.state.awayScore)")
                            .font(WidgetTheme.score(30))
                            .monospacedDigit()
                            .foregroundStyle(WidgetTheme.scoreOrange)
                            .contentTransition(.numericText())
                        Text(context.state.statusText)
                            .font(.caption.weight(.semibold))
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.attributes.leagueShortName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } compactLeading: {
                HStack(spacing: 4) {
                    TeamLogo(file: context.attributes.homeLogo, fallback: context.attributes.homeShortName, size: 18)
                    Text("\(context.state.homeScore)").monospacedDigit().font(.caption.weight(.heavy))
                }
            } compactTrailing: {
                HStack(spacing: 4) {
                    Text("\(context.state.awayScore)").monospacedDigit().font(.caption.weight(.heavy))
                    TeamLogo(file: context.attributes.awayLogo, fallback: context.attributes.awayShortName, size: 18)
                }
            } minimal: {
                Image(systemName: "basketball.fill")
                    .foregroundStyle(WidgetTheme.scoreOrange)
            }
            .widgetURL(URL(string: "courtside://game/\(context.attributes.gameId)"))
            .keylineTint(WidgetTheme.scoreOrange)
        }
    }
}

private struct LockScreenView: View {
    let attributes: GameActivityAttributes
    let state: GameActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 12) {
            team(logo: attributes.homeLogo, name: attributes.homeShortName)
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    if state.isLive {
                        Text("LIVE")
                            .font(.caption2.weight(.heavy))
                            .padding(.horizontal, 5)
                            .background(Capsule().fill(.red))
                    }
                    Text(attributes.leagueShortName)
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(WidgetTheme.scoreOrange)
                }
                Text("\(state.homeScore) : \(state.awayScore)")
                    .font(WidgetTheme.score(40))
                    .monospacedDigit()
                    .foregroundStyle(WidgetTheme.scoreOrange)
                    .contentTransition(.numericText())
                Text(state.statusText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .frame(maxWidth: .infinity)
            team(logo: attributes.awayLogo, name: attributes.awayShortName)
        }
        .foregroundStyle(.white)
        .padding()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(attributes.homeName) gegen \(attributes.awayName), \(state.homeScore) zu \(state.awayScore), \(state.statusText)")
    }

    private func team(logo: String?, name: String) -> some View {
        VStack(spacing: 4) {
            TeamLogo(file: logo, fallback: name, size: 44)
            Text(name)
                .font(.caption.weight(.bold).width(.condensed))
                .lineLimit(1)
        }
        .frame(width: 80)
    }
}

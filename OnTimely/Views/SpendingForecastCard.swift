import Charts
import Foundation
import SwiftUI

private enum ForecastPeriod: Int, CaseIterable {
    case oneMonth = 1, threeMonths = 3, sixMonths = 6, twelveMonths = 12

    var label: String { self == .oneMonth ? "Next month" : "Next \(rawValue) months" }
}

struct SpendingForecastCard: View {
    let subscriptions: [TrackedSubscription]
    let today: Date

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("payments.forecastCurrency") private var currency = Locale.current.currency?.identifier ?? "USD"
    @AppStorage("payments.forecastMonths") private var period: ForecastPeriod = .twelveMonths
    @State private var exchangeRates = SpendingExchangeRates()
    @State private var selectedCategory: SubscriptionCategory?
    @State private var hoveredSegment: ForecastSegment.ID?

    private let ringSize: CGFloat = 132
    private let innerRadius: CGFloat = 42

    private var needsExchangeRates: Bool {
        subscriptions.contains { $0.amount > 0 && $0.currencyCode != currency }
    }

    var body: some View {
        let end = SubscriptionSchedule.calendar.date(byAdding: .month, value: period.rawValue, to: today) ?? today
        let forecast = SubscriptionSpendingForecast(subscriptions: subscriptions, during: today..<end,
                                                    in: currency, rates: exchangeRates.table)
        let category = forecast.slices.first { $0.category == selectedCategory }

        VStack(alignment: .leading, spacing: 14) {
            controls
            if forecast.missingCurrencies.isEmpty {
                spendingSummary(forecast, category: category)
            } else {
                missingRatesNotice(forecast.missingCurrencies)
            }
        }
        .subscriptionCard()
        .onChange(of: period) { _, _ in hoveredSegment = nil }
        .onChange(of: currency) { _, _ in hoveredSegment = nil }
        .onChange(of: forecast.slices.map(\.category)) { _, categories in
            hoveredSegment = nil
            if let selectedCategory, !categories.contains(selectedCategory) { self.selectedCategory = nil }
        }
        .task(id: needsExchangeRates) {
            guard needsExchangeRates else { return }
            while !Task.isCancelled {
                await exchangeRates.refresh()
                do { try await Task.sleep(for: .seconds(15 * 60)) }
                catch { return }
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label("Spending forecast", systemImage: "chart.pie")
                    .font(TaskStyle.subheading).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Picker("Forecast currency", selection: $currency) {
                    ForEach(Set(Locale.commonISOCurrencyCodes + [currency]).sorted(), id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden().fixedSize()
                .help("Choose the currency for the combined spending forecast")
            }
            Picker("Forecast period", selection: $period) {
                ForEach(ForecastPeriod.allCases, id: \.self) { option in
                    Text("\(option.rawValue) mo").accessibilityLabel(option.label).tag(option)
                }
            }
            .pickerStyle(.segmented).labelsHidden().tint(TaskStyle.teal)
        }
    }

    @ViewBuilder
    private func spendingSummary(_ forecast: SubscriptionSpendingForecast, category: SubscriptionSpendingForecast.Slice?) -> some View {
        let segments = chartSegments(for: forecast, category: category)
        let total = category?.amount ?? forecast.total
        let highlight = segments.first { $0.id == hoveredSegment }
        let displayedAmount = highlight?.amount ?? total

        if let category {
            Button {
                showCategory(nil)
            } label: {
                Label("All categories", systemImage: "chevron.left")
            }
            .buttonStyle(.link).font(TaskStyle.metadata)
            .accessibilityHint("Return from \(category.category.rawValue) to the full spending forecast")
        }

        HStack(spacing: 16) {
            spendingRing(segments, highlight: highlight, total: total, category: category?.category)
                .frame(width: ringSize, height: ringSize)
            VStack(alignment: .leading, spacing: 5) {
                if let name = highlight?.name ?? category?.category.rawValue {
                    Text(name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                }
                Text(displayedAmount.formatted(.currency(code: currency)))
                    .font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.65)
                Text(period.label).font(TaskStyle.metadata).foregroundStyle(.secondary)
                if period != .oneMonth {
                    Text("\((displayedAmount / Decimal(period.rawValue)).formatted(.currency(code: currency))) monthly average")
                        .font(TaskStyle.metadata).foregroundStyle(TaskStyle.secondary).padding(.top, 3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }

        if segments.isEmpty {
            Text("No paid renewals in this period.").font(TaskStyle.metadata).foregroundStyle(.secondary)
        } else {
            TaskSeparator()
            VStack(spacing: 2) {
                ForEach(segments) { segment in
                    segmentRow(segment)
                }
            }
        }
        if let rateDay = forecast.rateDay {
            HStack(spacing: 6) {
                let date = rateDay.formatted(billingDateFormat.month(.abbreviated).day().year())
                if exchangeRates.refreshFailed {
                    Text("Saved rates from \(date)")
                } else {
                    Text("Exchange rates from \(date)")
                }
                Link("Frankfurter", destination: URL(string: "https://frankfurter.dev/")!)
            }
            .font(TaskStyle.metadata).foregroundStyle(.secondary)
        }
    }

    private func chartSegments(for forecast: SubscriptionSpendingForecast,
                               category: SubscriptionSpendingForecast.Slice?) -> [ForecastSegment] {
        guard let category else {
            return forecast.slices.map { slice in
                ForecastSegment(id: .category(slice.category), name: slice.category.rawValue,
                                amount: slice.amount, color: slice.category.chartColor)
            }
        }
        let palette = [category.category] + SubscriptionCategory.allCases.filter { $0 != category.category }
        return category.contributions.enumerated().map { index, contribution in
            ForecastSegment(id: .subscription(contribution.id), name: contribution.name, amount: contribution.amount,
                            color: palette[index % palette.count].chartColor, renewalCount: contribution.renewalCount)
        }
    }

    private func spendingRing(_ segments: [ForecastSegment], highlight: ForecastSegment?, total: Decimal,
                              category: SubscriptionCategory?) -> some View {
        ZStack {
            if segments.isEmpty {
                Circle().strokeBorder(TaskStyle.separator, lineWidth: 12).padding(7)
            } else {
                Chart(segments) { segment in
                    let isHovered = segment.id == hoveredSegment
                    SectorMark(angle: .value("Projected spending", segment.weight), innerRadius: .fixed(innerRadius),
                               outerRadius: .inset(isHovered && category == nil ? 1 : 7),
                               angularInset: segments.count > 1 ? 1 : 0)
                        .cornerRadius(3)
                        .foregroundStyle(segment.color)
                        .opacity(hoveredSegment == nil || isHovered ? 1 : 0.66)
                }
                .chartLegend(.hidden)
                .chartOverlay { proxy in
                    GeometryReader { geometry in
                        Color.clear.contentShape(Rectangle())
                            .onContinuousHover { phase in
                                switch phase {
                                case let .active(location):
                                    let segment = segment(at: location, in: geometry, proxy: proxy, segments: segments)
                                    if hoveredSegment != segment?.id { hoveredSegment = segment?.id }
                                case .ended:
                                    hoveredSegment = nil
                                }
                            }
                            .gesture(SpatialTapGesture().onEnded { event in
                                guard let hit = segment(at: event.location, in: geometry, proxy: proxy, segments: segments),
                                      case let .category(category) = hit.id else { return }
                                showCategory(category)
                            })
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: hoveredSegment)
            }
            Group {
                if let highlight, total > 0 {
                    Text((highlight.amount / total).formatted(.percent.precision(.fractionLength(0...1))))
                        .font(.system(size: 17, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(TaskStyle.text)
                } else {
                    Image(systemName: category?.symbol ?? "creditcard")
                        .font(.system(size: 24, weight: .light)).foregroundStyle(.secondary)
                }
            }
            .allowsHitTesting(false)
        }
        // The adjacent list provides the same values and category buttons to assistive technology.
        .accessibilityHidden(true)
    }

    private func segment(at location: CGPoint, in geometry: GeometryProxy, proxy: ChartProxy,
                         segments: [ForecastSegment]) -> ForecastSegment? {
        guard let anchor = proxy.plotFrame else { return nil }
        let frame = geometry[anchor]
        let radius = hypot(location.x - frame.midX, location.y - frame.midY)
        guard radius >= innerRadius, radius <= min(frame.width, frame.height) / 2 else { return nil }
        let plotPoint = CGPoint(x: location.x - frame.minX, y: location.y - frame.minY)
        guard let value = proxy.value(atAngle: proxy.angle(at: plotPoint), as: Double.self) else { return nil }

        var upperBound = 0.0
        for segment in segments {
            upperBound += segment.weight
            if value < upperBound { return segment }
        }
        return segments.last
    }

    @ViewBuilder
    private func segmentRow(_ segment: ForecastSegment) -> some View {
        let interactive = if case .category = segment.id { true } else { false }
        let row = HStack(spacing: 9) {
            Circle().fill(segment.color).frame(width: 8, height: 8).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(segment.name).lineLimit(1)
                if let count = segment.renewalCount {
                    Text(count == 1 ? "1 payment" : "\(count) payments").foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Text(segment.amount.formatted(.currency(code: currency)))
                .foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
            if interactive {
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary).accessibilityHidden(true)
            }
        }
        .font(TaskStyle.metadata)
        .padding(.horizontal, 8).padding(.vertical, 7)
        .background(hoveredSegment == segment.id ? TaskStyle.hover : Color.clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering { hoveredSegment = segment.id }
            else if hoveredSegment == segment.id { hoveredSegment = nil }
        }

        if case let .category(category) = segment.id {
            Button { showCategory(category) } label: { row }
                .buttonStyle(.plain)
                .accessibilityHint("See subscriptions in \(segment.name)")
        } else {
            row.accessibilityElement(children: .combine)
        }
    }

    private func showCategory(_ category: SubscriptionCategory?) {
        hoveredSegment = nil
        selectedCategory = category
    }

    private func missingRatesNotice(_ currencies: Set<String>) -> some View {
        let waiting = exchangeRates.isRefreshing || (exchangeRates.table == nil && !exchangeRates.refreshFailed)
        let codes = currencies.sorted().joined(separator: ", ")
        return HStack(spacing: 8) {
            if waiting {
                ProgressView().controlSize(.small)
                Text("Loading exchange rates…")
            } else {
                Text("Exchange rates unavailable for \(codes).")
                if exchangeRates.refreshFailed {
                    Spacer(minLength: 8)
                    Button("Retry") { Task { await exchangeRates.refresh(force: true) } }.buttonStyle(.link)
                }
            }
        }
        .font(TaskStyle.metadata).foregroundStyle(.secondary)
        .frame(minHeight: ringSize)
    }
}

private struct ForecastSegment: Identifiable {
    enum ID: Hashable {
        case category(SubscriptionCategory)
        case subscription(UUID)
    }

    let id: ID
    let name: String
    let amount: Decimal
    let color: Color
    var renewalCount: Int? = nil

    var weight: Double { NSDecimalNumber(decimal: amount).doubleValue }
}

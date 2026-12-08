import Foundation

@MainActor
final class SupportReportsState {
    private let service: any SupportServing
    private(set) var items: [SupportReport] = []
    private(set) var loading = false
    private(set) var error: Error?
    private var cursor: SupportCursor?
    private var seen: Set<SupportCursor> = []
    private var generation = 0
    private(set) var activeRequest: Task<Void, Never>?
    var onChange: (() -> Void)?
    var canLoadMore: Bool { cursor != nil }
    init(service: any SupportServing) { self.service = service }
    static func merge(_ old: [SupportReport], _ new: [SupportReport]) -> [SupportReport] {
        var values = old; var identities = Set(old.map(\.identity))
        for item in new where identities.insert(item.identity).inserted { values.append(item) }; return values
    }
    func cancel() { generation += 1; activeRequest?.cancel(); activeRequest = nil; loading = false }
    func clear() { cancel(); items = []; cursor = nil; seen = []; error = nil; onChange?() }
    func reload() { clear(); fetch(reset: true) }
    func loadMore() { guard cursor != nil, !loading else { return }; fetch(reset: false) }
    private func fetch(reset: Bool) {
        guard !loading else { return }; let epoch = generation, requested = reset ? nil : cursor
        loading = true; error = nil; onChange?()
        activeRequest = Task { [weak self] in
            guard let self else { return }
            do {
                let page = try await self.service.reports(cursor: requested)
                guard self.generation == epoch, !Task.isCancelled else { return }
                if let next = page.nextCursor, next == requested || self.seen.contains(next) { throw AccountError.invalidResponse }
                self.items = Self.merge(reset ? [] : self.items, page.items); self.cursor = page.nextCursor
                if let requested { self.seen.insert(requested) }
            } catch {
                guard self.generation == epoch, !Task.isCancelled else { return }; self.error = error
            }
            guard self.generation == epoch, !Task.isCancelled else { return }
            self.loading = false; self.activeRequest = nil; self.onChange?()
        }
    }
}

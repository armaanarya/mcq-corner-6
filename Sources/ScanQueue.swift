import Foundation

@MainActor
final class ScanQueue {
    typealias Capture = @MainActor () async throws -> Data
    typealias Solve = @Sendable (Data) async throws -> Answer

    private struct Scan {
        let image: Task<Data, Error>
        let beginSolving: () -> Void
        let finish: (Result<Answer, Error>) -> Void
    }

    private let solve: Solve
    private var pending: [Scan] = []
    private var activeImage: Task<Data, Error>?
    private var worker: Task<Void, Never>?
    var becameIdle: (() -> Void)?

    init(solve: @escaping Solve) { self.solve = solve }

    var isWorking: Bool { worker != nil }
    var waiting: Int { pending.count }

    func submit(
        capture: @escaping Capture,
        beginSolving: @escaping () -> Void,
        finish: @escaping (Result<Answer, Error>) -> Void
    ) {
        // Start acquiring the image at submission, even when solving an earlier image.
        let image = Task { try await capture() }
        pending.append(Scan(image: image, beginSolving: beginSolving, finish: finish))
        startWorker()
    }

    func cancel() {
        for scan in pending { scan.image.cancel() }
        pending.removeAll()
        activeImage?.cancel()
        worker?.cancel()
    }

    private func startWorker() {
        guard worker == nil, !pending.isEmpty else { return }
        worker = Task { await drain() }
    }

    private func drain() async {
        defer {
            activeImage = nil
            worker = nil
            if pending.isEmpty { becameIdle?() } else { startWorker() }
        }

        while !Task.isCancelled, !pending.isEmpty {
            let scan = pending.removeFirst()
            activeImage = scan.image
            do {
                let image = try await scan.image.value
                try Task.checkCancellation()
                scan.beginSolving()
                let answer = try await solve(image)
                try Task.checkCancellation()
                scan.finish(.success(answer))
            } catch {
                if !Task.isCancelled { scan.finish(.failure(error)) }
            }
            activeImage = nil
        }
    }
}

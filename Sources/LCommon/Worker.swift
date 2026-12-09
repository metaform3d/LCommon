
// The worker for a work gang must be able to instantiate other identical workers
// to fill out the rest of the gang. Jobs will be pulled from the queue and assigned
// to a worker.
//
// The `process` method is called first for each job, which runs in parallel with
// the same method on other workers. When that completes `combine` is called to complete
// the job, and that call is serialized with other workers so it's safe to access
// shared state.
//
// NOTE: Sendable conformance is technically required, but can mostly be unchecked
// provided that `process` doesn't access shared state
//
public protocol Worker: Sendable {
    associatedtype Job: Sendable

    /// Create a new worker
    func spawn() -> Self
    /// Compute the result of a job (called on worker thread)
    func process(_ job: Job)
    /// Combine result into shared pool (called on gang thread)
    /// Returns additional jobs resulting from merging previous work
    func combine() -> [Job]
}

public actor WorkGang<W: Worker> {
    private let workers: [W]
    private var available: Set<Int>
    private var pending: [W.Job] = []
    private var completions: [@Sendable () -> Void] = []
    private var isComplete = false

    public init(_ worker: W, count: Int = 8) {
        var workers: [W] = [worker]
        for _ in 1 ..< count {
            workers.append(worker.spawn())
        }
        self.workers = workers
        self.available = Set(workers.indices)
    }

    public var isIdle: Bool { available.count == workers.count && pending.isEmpty }

    public func addWork(_ unit: W.Job) {
        assert(!isComplete)
        pending.append(unit)
        schedule()
    }

    public func onCompletion(_ closure: @escaping @Sendable () -> Void) {
        if isComplete {
            closure()
        } else {
            completions.append(closure)
            checkCompletion()
        }
    }

    public func awaitCompletion() async {
        await withCheckedContinuation { continuation in
            onCompletion {
                continuation.resume()
            }
        }
    }

    private func grabWork() -> W.Job? {
        pending.popLast()
    }

    private func runWorker(index: Int, job: W.Job) {
        available.remove(index)
        let worker = workers[index]
        Task.detached {
            var work: W.Job? = job
            while let next = work {
                worker.process(next)
                await self.combine(index: index)
                work = await self.grabWork()
            }
            await self.release(index: index)
        }
    }

    private func combine(index: Int) {
        let next = workers[index].combine()
        if !next.isEmpty {
            pending.append(contentsOf: next)
            schedule()
        }
    }

    private func release(index: Int) {
        available.insert(index)
        schedule()
    }

    private func schedule() {
        while true {
            guard let index = available.first, let job = grabWork() else {
                checkCompletion()
                return
            }
            runWorker(index: index, job: job)
        }
    }

    private func checkCompletion() {
        if !completions.isEmpty, isIdle {
            isComplete = true
            for closure in completions {
                closure()
            }
            completions.removeAll()
        }
    }
}

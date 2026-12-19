import Synchronization

enum AsyncContainerError: Error {
    case computedValueDeferred
    case waitingForComputedValue
}

final class AsyncContainer<Value: Sendable>: Sendable {
    typealias ValueClosure = @Sendable () async throws -> Value?
    typealias ResultContinuation = CheckedContinuation<Value?, Error>
    struct Compute {
        let ident: UInt64
        let task: Task<Void, Never>
        let continuations: [ResultContinuation]

        func inheriting(continuations other: [ResultContinuation]) -> Compute {
            .init(
                ident: ident,
                task: task,
                continuations: other
            )
        }

        func with(continuation: ResultContinuation) -> Compute {
            .init(
                ident: ident,
                task: task,
                continuations: continuations + [continuation]
            )
        }
    }

    enum State {
        case valid(Result<Value?, Error>)
        case deferred(ValueClosure)
        case waiting(Compute)

        var continuations: [ResultContinuation] {
            switch self {
            case .waiting(let compute):
                return compute.continuations
            default:
                return []
            }
        }

        func allowNewResult(_ deferredId: UInt64?) -> Bool {
            if case .waiting(let compute) = self {
                guard let deferredId else {
                    compute.task.cancel()
                    return true
                }
                return compute.ident == deferredId
            }
            return deferredId == nil
        }
    }
    private let state: Mutex<State> = .init(.valid(.success(nil)))
    private let nextId = Atomic<UInt64>(0)

    deinit {
        let list = state.withLock { $0.continuations }
        for continuation in list {
            continuation.resume(throwing: CancellationError())
        }
    }

    var valueSnapshot: Value? {
        get throws {
            try state.withLock { state in
                switch state {
                case .valid(let value):
                    return try value.get()
                case .deferred:
                    throw AsyncContainerError.computedValueDeferred
                case .waiting:
                    throw AsyncContainerError.waitingForComputedValue
                }
            }
        }
    }

    func setValue(_ value: Value?) {
        setAndBroadcast(.success(value))
    }

    func setValue(immediate: Bool, _ closure: @escaping ValueClosure) {
        state.withLock { state in
            switch state {
            case .valid, .deferred:
                if immediate {
                    state = .waiting(spawn(closure))
                } else {
                    state = .deferred(closure)
                }
            case .waiting(let compute):
                compute.task.cancel()
                state = .waiting(spawn(closure).inheriting(continuations: compute.continuations))
            }
        }
    }

    func getValue() async throws -> Value? {
        try await withCheckedThrowingContinuation { cont in
            let result: Result<Value?, Error>? = state.withLock { state in
                switch state {
                case .valid(let value):
                    return value
                case .deferred(let closure):
                    state = .waiting(spawn(closure).with(continuation: cont))
                    return nil
                case .waiting(let compute):
                    state = .waiting(compute.with(continuation: cont))
                    return nil
                }
            }
            if let result {
                cont.resume(with: result)
            }
        }
    }

    private func spawn(_ closure: @escaping ValueClosure) -> Compute {
        let id = nextId.add(1, ordering: .relaxed).newValue
        return .init(
            ident: id,
            task: Task { [weak self] in
                do {
                    let value = try await closure()
                    guard !Task.isCancelled else { return }
                    self?.setAndBroadcast(.success(value), for: id)
                } catch {
                    guard !Task.isCancelled else { return }
                    self?.setAndBroadcast(.failure(error), for: id)
                }
            },
            continuations: []
        )
    }

    private func setAndBroadcast(_ result: Result<Value?, Error>, for id: UInt64? = nil) {
        let list: [ResultContinuation] = state.withLock { state in
            guard state.allowNewResult(id) else { return [] }
            let list = state.continuations
            state = .valid(result)
            return list
        }
        for continuation in list {
            continuation.resume(with: result)
        }
    }
}

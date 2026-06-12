import Foundation

enum SortMode: String, CaseIterable, Sendable {
    case memory
    case cpu
    case name

    var title: String {
        switch self {
        case .memory: "Memory"
        case .cpu: "CPU"
        case .name: "Name"
        }
    }
}

struct Preferences: Sendable {
    var refreshInterval: TimeInterval
    var sortMode: SortMode
    var memoryWarningPercent: Double
    var cpuWarningPercent: Double

    static let standard = Preferences(
        refreshInterval: 15,
        sortMode: .memory,
        memoryWarningPercent: 80,
        cpuWarningPercent: 300
    )

    static func load() -> Preferences {
        let defaults = UserDefaults.standard
        let storedSortMode = defaults.string(forKey: "sortMode").flatMap(SortMode.init(rawValue:))

        var preferences = Preferences.standard
        preferences.refreshInterval = defaults.object(forKey: "refreshInterval") as? TimeInterval ?? preferences.refreshInterval
        preferences.sortMode = storedSortMode ?? preferences.sortMode
        preferences.memoryWarningPercent = defaults.object(forKey: "memoryWarningPercent") as? Double ?? preferences.memoryWarningPercent
        preferences.cpuWarningPercent = defaults.object(forKey: "cpuWarningPercent") as? Double ?? preferences.cpuWarningPercent
        return preferences
    }

    func save() {
        let defaults = UserDefaults.standard
        defaults.set(refreshInterval, forKey: "refreshInterval")
        defaults.set(sortMode.rawValue, forKey: "sortMode")
        defaults.set(memoryWarningPercent, forKey: "memoryWarningPercent")
        defaults.set(cpuWarningPercent, forKey: "cpuWarningPercent")
    }
}

struct ContainerMetric: Equatable, Sendable {
    let id: String
    let name: String
    let composeProject: String?
    let cpuPercent: Double
    let memoryPercent: Double
    let memoryUsedBytes: Double
    let memoryLimitBytes: Double
    let networkIO: String
    let blockIO: String
    let pids: String

    func with(composeProject: String?) -> ContainerMetric {
        ContainerMetric(
            id: id,
            name: name,
            composeProject: composeProject,
            cpuPercent: cpuPercent,
            memoryPercent: memoryPercent,
            memoryUsedBytes: memoryUsedBytes,
            memoryLimitBytes: memoryLimitBytes,
            networkIO: networkIO,
            blockIO: blockIO,
            pids: pids
        )
    }
}

struct ContainerGroup: Equatable, Sendable {
    let title: String
    let containers: [ContainerMetric]
    let isStandalone: Bool

    var totalCPUPercent: Double {
        containers.reduce(0) { $0 + $1.cpuPercent }
    }

    var totalMemoryUsedBytes: Double {
        containers.reduce(0) { $0 + $1.memoryUsedBytes }
    }
}

struct DockerSnapshot: Equatable, Sendable {
    let generatedAt: Date
    let containers: [ContainerMetric]
    let errorMessage: String?

    static let empty = DockerSnapshot(generatedAt: Date(), containers: [], errorMessage: nil)

    var totalCPUPercent: Double {
        containers.reduce(0) { $0 + $1.cpuPercent }
    }

    var totalMemoryUsedBytes: Double {
        containers.reduce(0) { $0 + $1.memoryUsedBytes }
    }

    var memoryLimitBytes: Double {
        containers.map(\.memoryLimitBytes).max() ?? 0
    }

    var totalMemoryPercent: Double {
        guard memoryLimitBytes > 0 else { return 0 }
        return (totalMemoryUsedBytes / memoryLimitBytes) * 100
    }

    var isDockerUnavailable: Bool {
        errorMessage != nil
    }

    func sorted(by sortMode: SortMode) -> [ContainerMetric] {
        switch sortMode {
        case .memory:
            containers.sorted {
                if $0.memoryUsedBytes == $1.memoryUsedBytes {
                    return $0.name.localizedStandardCompare($1.name) == .orderedAscending
                }
                return $0.memoryUsedBytes > $1.memoryUsedBytes
            }
        case .cpu:
            containers.sorted {
                if $0.cpuPercent == $1.cpuPercent {
                    return $0.name.localizedStandardCompare($1.name) == .orderedAscending
                }
                return $0.cpuPercent > $1.cpuPercent
            }
        case .name:
            containers.sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }
    }

    func grouped(by sortMode: SortMode) -> [ContainerGroup] {
        let sortedContainers = sorted(by: sortMode)
        var composeGroups: [String: [ContainerMetric]] = [:]
        var standalone: [ContainerMetric] = []

        for container in sortedContainers {
            if let project = container.composeProject, !project.isEmpty {
                composeGroups[project, default: []].append(container)
            } else {
                standalone.append(container)
            }
        }

        var groups = composeGroups.map { project, containers in
            ContainerGroup(title: project, containers: containers, isStandalone: false)
        }

        groups.sort { left, right in
            switch sortMode {
            case .memory:
                if left.totalMemoryUsedBytes == right.totalMemoryUsedBytes {
                    return left.title.localizedStandardCompare(right.title) == .orderedAscending
                }
                return left.totalMemoryUsedBytes > right.totalMemoryUsedBytes
            case .cpu:
                if left.totalCPUPercent == right.totalCPUPercent {
                    return left.title.localizedStandardCompare(right.title) == .orderedAscending
                }
                return left.totalCPUPercent > right.totalCPUPercent
            case .name:
                return left.title.localizedStandardCompare(right.title) == .orderedAscending
            }
        }

        if !standalone.isEmpty {
            groups.append(ContainerGroup(title: "Standalone", containers: standalone, isStandalone: true))
        }

        return groups
    }
}

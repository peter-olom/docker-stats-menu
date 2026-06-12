import Testing
@testable import DockerMenuMeter

@Test func parsesDockerStatsJSONLines() throws {
    let output = """
    {"BlockIO":"778MB / 2.29MB","CPUPerc":"0.07%","ID":"9243da332f9d","MemPerc":"1.69%","MemUsage":"278.1MiB / 16.07GiB","Name":"reporter-app-1","NetIO":"7.66MB / 49.3MB","PIDs":"60"}
    {"BlockIO":"423MB / 4.87MB","CPUPerc":"12.49%","ID":"05440c79896c","MemPerc":"6.69%","MemUsage":"1.074GiB / 16.07GiB","Name":"api","NetIO":"32MB / 174MB","PIDs":"34"}
    """

    let metrics = try DockerStatsParser.parse(output)

    #expect(metrics.count == 2)
    #expect(metrics[0].name == "reporter-app-1")
    #expect(metrics[0].composeProject == nil)
    #expect(metrics[0].cpuPercent == 0.07)
    #expect(metrics[1].name == "api")
    #expect(metrics[1].cpuPercent == 12.49)
    #expect(metrics[1].memoryUsedBytes > 1_000_000_000)
}

@Test func parsesSizeUnits() {
    #expect(SizeFormatter.bytes(from: "836KiB") == 856_064)
    #expect(SizeFormatter.bytes(from: "1MiB") == 1_048_576)
    #expect(SizeFormatter.bytes(from: "1.5GiB") == 1_610_612_736)
    #expect(SizeFormatter.bytes(from: "7.66MB") == 7_660_000)
}

@Test func sortsSnapshotByMemoryCPUAndName() {
    let first = ContainerMetric(
        id: "a",
        name: "web",
        composeProject: "app",
        cpuPercent: 5,
        memoryPercent: 10,
        memoryUsedBytes: 200,
        memoryLimitBytes: 1000,
        networkIO: "",
        blockIO: "",
        pids: "1"
    )
    let second = ContainerMetric(
        id: "b",
        name: "api",
        composeProject: "app",
        cpuPercent: 10,
        memoryPercent: 5,
        memoryUsedBytes: 100,
        memoryLimitBytes: 1000,
        networkIO: "",
        blockIO: "",
        pids: "1"
    )
    let snapshot = DockerSnapshot(generatedAt: .now, containers: [first, second], errorMessage: nil)

    #expect(snapshot.sorted(by: .memory).map(\.name) == ["web", "api"])
    #expect(snapshot.sorted(by: .cpu).map(\.name) == ["api", "web"])
    #expect(snapshot.sorted(by: .name).map(\.name) == ["api", "web"])
}

@Test func groupsContainersByComposeProject() {
    let compose = ContainerMetric(
        id: "a",
        name: "web",
        composeProject: "app",
        cpuPercent: 5,
        memoryPercent: 10,
        memoryUsedBytes: 200,
        memoryLimitBytes: 1000,
        networkIO: "",
        blockIO: "",
        pids: "1"
    )
    let standalone = ContainerMetric(
        id: "b",
        name: "redis",
        composeProject: nil,
        cpuPercent: 1,
        memoryPercent: 5,
        memoryUsedBytes: 100,
        memoryLimitBytes: 1000,
        networkIO: "",
        blockIO: "",
        pids: "1"
    )
    let snapshot = DockerSnapshot(generatedAt: .now, containers: [standalone, compose], errorMessage: nil)
    let groups = snapshot.grouped(by: .memory)

    #expect(groups.map(\.title) == ["app", "Standalone"])
    #expect(groups[0].containers.map(\.name) == ["web"])
    #expect(groups[1].containers.map(\.name) == ["redis"])
}

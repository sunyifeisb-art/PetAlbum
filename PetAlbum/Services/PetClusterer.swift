import Foundation

/// 把同一物种的影像按"视觉相似 + 时间接近"聚成不同的宠物
enum PetClusterer {

    /// 特征距离阈值：小于该值视为同一只
    /// 0.85 是实测比较稳的值，太松会把两只猫合成一只，太紧会把一只猫拆成两只
    static let defaultDistanceThreshold: Float = 0.85

    /// 相邻两张影像的最大时间间隔（天）
    /// 超过这个间隔即使长得像也不合并，避免把先养的猫和后养的猫混在一起
    static let defaultMaxDayGap: Int = 400

    /// 参考样本上限：太少跟不上外貌变化，太多会拖慢距离计算
    private static let maxReferences = 8

    /// 一个聚类簇
    private struct Cluster {
        var members: [Int]
        var species: AnimalSpecies
        var referencePrints: [[Float]]
        var dates: [Date]
    }

    /// 聚类入口
    /// - Parameters:
    ///   - items: 已识别的影像（带 featurePrint）
    ///   - prints: 与 items 一一对应的特征向量
    /// - Returns: 每个 item 对应的 cluster 序号
    static func cluster(
        items: [MediaItem],
        prints: [[Float]?],
        distanceThreshold: Float = defaultDistanceThreshold,
        maxDayGap: Int = defaultMaxDayGap,
        minClusterSize: Int = 2
    ) -> [Int] {
        guard !items.isEmpty else { return [] }

        // 按物种分组，组内按时间排序
        var result = [Int](repeating: -1, count: items.count)
        var clusters: [Cluster] = []

        let grouped = Dictionary(grouping: items.indices) { items[$0].species }

        for (species, indices) in grouped {
            let sorted = indices.sorted { items[$0].creationDate < items[$1].creationDate }
            var localClusters: [Cluster] = []

            for index in sorted {
                let item = items[index]
                let print = prints[index]

                var bestCluster: Int?
                var bestDistance = Float.greatestFiniteMagnitude

                for (clusterIndex, cluster) in localClusters.enumerated() {
                    // 时间窗口检查
                    guard let lastDate = cluster.dates.last else { continue }
                    let gap = Calendar.current.dateComponents(
                        [.day], from: lastDate, to: item.creationDate
                    ).day ?? 0
                    if gap > maxDayGap { continue }

                    // 与簇内参考样本比较，取最小距离
                    guard let print = print else {
                        // 没有特征向量时，只按时间归属
                        bestCluster = clusterIndex
                        bestDistance = 0
                        continue
                    }
                    var clusterBest = Float.greatestFiniteMagnitude
                    for reference in cluster.referencePrints {
                        let d = AnimalDetector.distance(print, reference)
                        if d < clusterBest { clusterBest = d }
                    }
                    if clusterBest < bestDistance {
                        bestDistance = clusterBest
                        bestCluster = clusterIndex
                    }
                }

                if let clusterIndex = bestCluster, bestDistance <= distanceThreshold {
                    localClusters[clusterIndex].members.append(index)
                    localClusters[clusterIndex].dates.append(item.creationDate)
                    if let print = print {
                        // 滑动窗口：影像按时间正序进来，挤掉最老的样本。
                        // 只留最早的几张会让成年后的照片匹配不上幼年样本，整只被拆开。
                        var refs = localClusters[clusterIndex].referencePrints
                        refs.append(print)
                        if refs.count > maxReferences {
                            refs.removeFirst(refs.count - maxReferences)
                        }
                        localClusters[clusterIndex].referencePrints = refs
                    }
                } else {
                    localClusters.append(
                        Cluster(
                            members: [index],
                            species: species,
                            referencePrints: print.map { [$0] } ?? [],
                            dates: [item.creationDate]
                        )
                    )
                }
            }

            // 合并过小的簇：只有 1 张照片的簇并入同物种最近的簇，避免碎片
            localClusters = mergeSmallClusters(
                localClusters,
                items: items,
                minClusterSize: minClusterSize,
                maxDayGap: maxDayGap
            )

            for cluster in localClusters {
                let clusterID = clusters.count
                clusters.append(cluster)
                for member in cluster.members {
                    result[member] = clusterID
                }
            }
        }

        // 把 -1（未归类）分配给同物种最近时间的簇
        for index in items.indices where result[index] == -1 {
            result[index] = nearestCluster(
                for: items[index], index: index, items: items, result: result
            )
        }

        return result
    }

    private static func mergeSmallClusters(
        _ clusters: [Cluster],
        items: [MediaItem],
        minClusterSize: Int,
        maxDayGap: Int
    ) -> [Cluster] {
        var large = clusters.filter { $0.members.count >= minClusterSize }
        let small = clusters.filter { $0.members.count < minClusterSize }

        guard !large.isEmpty else {
            // 全部都很小：把同物种的全部并成一个
            if clusters.isEmpty { return clusters }
            var merged = clusters[0]
            for cluster in clusters.dropFirst() {
                merged.members.append(contentsOf: cluster.members)
                merged.dates.append(contentsOf: cluster.dates)
                merged.referencePrints.append(contentsOf: cluster.referencePrints)
            }
            merged.dates.sort()
            return [merged]
        }

        for cluster in small {
            guard let firstDate = cluster.dates.first else { continue }
            var target: Int?
            var smallestGap = Int.max
            for (index, candidate) in large.enumerated() {
                guard candidate.species == cluster.species else { continue }
                let candidateDate = candidate.dates.first ?? firstDate
                let gap = abs(
                    Calendar.current.dateComponents(
                        [.day], from: candidateDate, to: firstDate
                    ).day ?? 0
                )
                if gap < smallestGap, gap <= maxDayGap {
                    smallestGap = gap
                    target = index
                }
            }
            if let target = target {
                large[target].members.append(contentsOf: cluster.members)
                large[target].dates.append(contentsOf: cluster.dates)
                large[target].dates.sort()
                large[target].referencePrints.append(contentsOf: cluster.referencePrints)
                if large[target].referencePrints.count > maxReferences {
                    let overflow = large[target].referencePrints.count - maxReferences
                    large[target].referencePrints.removeFirst(overflow)
                }
            } else {
                large.append(cluster)
            }
        }

        return large
    }

    private static func nearestCluster(
        for item: MediaItem,
        index: Int,
        items: [MediaItem],
        result: [Int]
    ) -> Int {
        var target = -1
        var smallestGap = Int.max
        for other in items.indices where result[other] >= 0 {
            guard items[other].species == item.species else { continue }
            let gap = abs(
                Calendar.current.dateComponents(
                    [.day], from: items[other].creationDate, to: item.creationDate
                ).day ?? 0
            )
            if gap < smallestGap {
                smallestGap = gap
                target = result[other]
            }
        }
        return target >= 0 ? target : 0
    }
}

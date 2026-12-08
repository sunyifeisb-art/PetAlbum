import Foundation
import Vision
import UIKit

/// 单张图片的识别结果
struct DetectionResult {
    var species: AnimalSpecies
    var confidence: Float
    /// 用于聚类的特征向量
    var featurePrint: [Float]?
}

/// 基于 Vision 的动物识别 + 特征提取
///
/// 主检测器用 VNRecognizeAnimalsRequest：Apple 内置的猫狗识别模型，
/// 比通用图像分类器精确得多，且直接给出 Cat / Dog 标签。
/// 若主检测器没有命中，再用 VNClassifyImageRequest 兜底找其他动物关键词。
enum AnimalDetector {

    /// 识别阈值：低于这个置信度视为没有动物
    static let minConfidence: Float = 0.30

    static func detect(in cgImage: CGImage) -> DetectionResult? {
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])

        // 1. 猫狗专用识别
        let animalRequest = VNRecognizeAnimalsRequest()
        do {
            try handler.perform([animalRequest])
        } catch {
            return nil
        }

        if let observations = animalRequest.results, !observations.isEmpty {
            var best: (AnimalSpecies, Float)?
            for observation in observations {
                for label in observation.labels {
                    let identifier = label.identifier.lowercased()
                    let species: AnimalSpecies
                    if identifier.contains("cat") {
                        species = .cat
                    } else if identifier.contains("dog") {
                        species = .dog
                    } else {
                        continue
                    }
                    let score = label.confidence
                    if best == nil || score > best!.1 {
                        best = (species, score)
                    }
                }
            }
            if let best = best, best.1 >= minConfidence {
                return DetectionResult(
                    species: best.0,
                    confidence: best.1,
                    featurePrint: featurePrint(in: cgImage)
                )
            }
        }

        // 2. 兜底：通用分类器找其他动物
        let classifyRequest = VNClassifyImageRequest()
        do {
            try handler.perform([classifyRequest])
        } catch {
            return nil
        }

        if let observations = classifyRequest.results {
            var best: (AnimalSpecies, Float)?
            for observation in observations {
                let identifier = observation.identifier.lowercased()
                guard containsAnimalKeyword(identifier) else { continue }
                let species = speciesForClassifierLabel(identifier)
                if best == nil || observation.confidence > best!.1 {
                    best = (species, observation.confidence)
                }
            }
            if let best = best, best.1 >= minConfidence {
                return DetectionResult(
                    species: best.0,
                    confidence: best.1,
                    featurePrint: featurePrint(in: cgImage)
                )
            }
        }

        return nil
    }

    /// 提取图片特征向量，用于后续聚类判断"是不是同一只"
    static func featurePrint(in cgImage: CGImage) -> [Float]? {
        let request = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        guard let observation = request.results?.first as? VNFeaturePrintObservation else {
            return nil
        }
        let data = observation.data
        let count = data.count / MemoryLayout<Float>.size
        guard count > 0 else { return nil }
        var vector = [Float](repeating: 0, count: count)
        _ = vector.withUnsafeMutableBytes { buffer in
            data.copyBytes(to: buffer)
        }
        return vector
    }

    /// 两个特征向量之间的距离（欧氏距离，已归一化维度）
    static func distance(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count, !a.isEmpty else { return .greatestFiniteMagnitude }
        var sum: Float = 0
        for i in 0..<a.count {
            let diff = a[i] - b[i]
            sum += diff * diff
        }
        return sqrt(sum)
    }

    /// 把分类器标签映射回物种（兜底路径同样要区分猫狗）
    private static func speciesForClassifierLabel(_ identifier: String) -> AnimalSpecies {
        for keyword in AnimalSpecies.cat.classifierKeywords where identifier.contains(keyword) {
            return .cat
        }
        for keyword in AnimalSpecies.dog.classifierKeywords where identifier.contains(keyword) {
            return .dog
        }
        return .other
    }

    private static func containsAnimalKeyword(_ identifier: String) -> Bool {
        let keywords = [
            "cat", "dog", "kitten", "puppy", "feline", "canine", "rabbit",
            "hamster", "bird", "parrot", "guinea pig", "ferret", "turtle",
            "tortoise", "lizard", "snake", "fish", "hedgehog", "chinchilla"
        ]
        return keywords.contains { identifier.contains($0) }
    }
}

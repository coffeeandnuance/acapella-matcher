import Foundation

struct MatchEngine {
    func buildMatches(acapellas: [Track], instrumentals: [Track]) -> [Track.ID: [TrackMatch]] {
        var result: [Track.ID: [TrackMatch]] = [:]

        for acapella in acapellas {
            let matches = instrumentals.compactMap { instrumental -> TrackMatch? in
                let keyCompatibility = KeyCompatibilityEvaluator.evaluate(acapella.key, instrumental.key)
                if !keyCompatibility.isAcceptable, acapella.key != nil, instrumental.key != nil {
                    return nil
                }

                let bpmCompatibility = BPMCompatibilityEvaluator.evaluate(
                    vocalBPM: acapella.bpm,
                    instrumentalBPM: instrumental.bpm
                )

                guard bpmCompatibility.isCompatible else {
                    return nil
                }

                let score = keyCompatibility.score + bpmCompatibility.score
                return TrackMatch(
                    instrumental: instrumental,
                    keyCompatibility: keyCompatibility,
                    bpmCompatibility: bpmCompatibility,
                    matchScore: score
                )
            }
            .sorted(by: { $0.matchScore < $1.matchScore })

            result[acapella.id] = matches
        }

        return result
    }
}

enum KeyCompatibilityEvaluator {
    static func evaluate(_ acapellaKey: MusicalKey?, _ instrumentalKey: MusicalKey?) -> KeyCompatibility {
        guard let acapellaKey, let instrumentalKey else {
            return .unknown
        }

        if acapellaKey == instrumentalKey {
            return .exact
        }

        if acapellaKey.parallel() == instrumentalKey {
            return .parallel
        }

        if acapellaKey.relative() == instrumentalKey {
            return .relative
        }

        if acapellaKey.isCircleNeighbour(of: instrumentalKey) {
            return .fourthFifth
        }

        if acapellaKey.semitoneDistance(to: instrumentalKey) <= 2 {
            return .close
        }

        return .distant
    }
}

enum BPMCompatibilityEvaluator {
    static func evaluate(vocalBPM: Double?, instrumentalBPM: Double?) -> BPMCompatibility {
        guard let vocalBPM, let instrumentalBPM else {
            return BPMCompatibility(
                mode: .unknown,
                bpmDifference: nil,
                tempoAdjustmentPercent: nil,
                referenceBPM: nil,
                isCompatible: true
            )
        }

        let tolerance: Double = 3.0
        let directDiff = abs(vocalBPM - instrumentalBPM)
        if directDiff <= tolerance {
            return BPMCompatibility(
                mode: .direct,
                bpmDifference: directDiff,
                tempoAdjustmentPercent: percentChange(source: vocalBPM, target: instrumentalBPM),
                referenceBPM: instrumentalBPM,
                isCompatible: true
            )
        }

        let doubleTimeTarget = instrumentalBPM * 2
        let doubleDiff = abs(vocalBPM - doubleTimeTarget)
        if doubleDiff <= tolerance {
            return BPMCompatibility(
                mode: .doubleTime,
                bpmDifference: doubleDiff,
                tempoAdjustmentPercent: percentChange(source: vocalBPM, target: doubleTimeTarget),
                referenceBPM: doubleTimeTarget,
                isCompatible: true
            )
        }

        let halfTimeTarget = instrumentalBPM / 2
        let halfDiff = abs(vocalBPM - halfTimeTarget)
        if halfDiff <= tolerance {
            return BPMCompatibility(
                mode: .halfTime,
                bpmDifference: halfDiff,
                tempoAdjustmentPercent: percentChange(source: vocalBPM, target: halfTimeTarget),
                referenceBPM: halfTimeTarget,
                isCompatible: true
            )
        }

        return BPMCompatibility(
            mode: .direct,
            bpmDifference: directDiff,
            tempoAdjustmentPercent: percentChange(source: vocalBPM, target: instrumentalBPM),
            referenceBPM: instrumentalBPM,
            isCompatible: false
        )
    }

    private static func percentChange(source: Double, target: Double) -> Double {
        ((target / source) - 1.0) * 100.0
    }
}

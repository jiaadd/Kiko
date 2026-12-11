import Foundation

/// Reads a bounded subset of the traditional PKCS#7 App Receipt format.
/// This is ownership matching only. Apple/relay signature validation remains server-side.
enum gSOPMC0D2D8S {
    static func fHLfn9c4RQe5(_ tASIZ5k1HSRiL: Data, productID LHxszBqZp6Rj: String,
                                 transactionID EKPrQzR2GHidX0P3Q: String, quantity JlLpvTDq0KtYujjgyJKl: Int = 1) -> Bool {
        guard !tASIZ5k1HSRiL.isEmpty, tASIZ5k1HSRiL.count <= 8 * 1024 * 1024,
              !LHxszBqZp6Rj.isEmpty, !EKPrQzR2GHidX0P3Q.isEmpty, JlLpvTDq0KtYujjgyJKl == 1 else { return false }
        do {
            let dI4lSoUAwY5NPnVMigbG = try SFFxQYmMhnj65d6qvJ.hJvkPWk8pqP(Array(tASIZ5k1HSRiL))
            guard dI4lSoUAwY5NPnVMigbG.hRD6Cdf3vJBiEGB == 0x30 else { return false }
            let KJwRVyGWYAYUp7TZQDVl = try dI4lSoUAwY5NPnVMigbG.ErLC2AnE9()
            guard KJwRVyGWYAYUp7TZQDVl.count == 2, KJwRVyGWYAYUp7TZQDVl[0].hRD6Cdf3vJBiEGB == 0x06,
                  KJwRVyGWYAYUp7TZQDVl[0].fgAH3oWhKnaV42k == [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x07, 0x02],
                  KJwRVyGWYAYUp7TZQDVl[1].hRD6Cdf3vJBiEGB == 0xa0 else { return false }
            let nj2uTribR7q9Oe = try SFFxQYmMhnj65d6qvJ.hJvkPWk8pqP(KJwRVyGWYAYUp7TZQDVl[1].fgAH3oWhKnaV42k)
            guard nj2uTribR7q9Oe.hRD6Cdf3vJBiEGB == 0x30 else { return false }
            let s7VCUapg48xLKBPm = try nj2uTribR7q9Oe.ErLC2AnE9()
            guard s7VCUapg48xLKBPm.count >= 3, s7VCUapg48xLKBPm[0].hRD6Cdf3vJBiEGB == 0x02,
                  s7VCUapg48xLKBPm[1].hRD6Cdf3vJBiEGB == 0x31, s7VCUapg48xLKBPm[2].hRD6Cdf3vJBiEGB == 0x30 else { return false }
            let nh0eADgF43nKcqB = try s7VCUapg48xLKBPm[2].ErLC2AnE9()
            guard nh0eADgF43nKcqB.count == 2, nh0eADgF43nKcqB[0].hRD6Cdf3vJBiEGB == 0x06,
                  nh0eADgF43nKcqB[0].fgAH3oWhKnaV42k == [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x07, 0x01],
                  nh0eADgF43nKcqB[1].hRD6Cdf3vJBiEGB == 0xa0 else { return false }
            let heMfj6ooWng6yP = try SFFxQYmMhnj65d6qvJ.hJvkPWk8pqP(nh0eADgF43nKcqB[1].fgAH3oWhKnaV42k)
            guard heMfj6ooWng6yP.hRD6Cdf3vJBiEGB == 0x04 else { return false }
            let IBVS6syooc0 = try yVxud3n9qnIjTyaDnDw(heMfj6ooWng6yP.fgAH3oWhKnaV42k)
            for (PHzCMeE3qW, NPLxyzAIiFfnbLAzZ7) in IBVS6syooc0 where PHzCMeE3qW == 17 {
                let gtKavyUjL0A5GrEm87 = try yVxud3n9qnIjTyaDnDw(NPLxyzAIiFfnbLAzZ7)
                var nh7NGNIPLWqtPPp9: String?, xaT50RZqYbVK: String?, k1yYoQDt4J: Int?
                var kOQVvLHz7h = false
                var VgRk1pbB3kSdW0Z = Set<Int>()
                for (jPDbi8ifpXUFZBqd9wcP, BYVmEePL5PZfr34OeLs2) in gtKavyUjL0A5GrEm87 {
                    guard VgRk1pbB3kSdW0Z.insert(jPDbi8ifpXUFZBqd9wcP).inserted else { throw rM8tgJVw3GZWubbqQu3P.NKwNztQSeFJ7xPg }
                    switch jPDbi8ifpXUFZBqd9wcP {
                    case 1701: k1yYoQDt4J = try SFFxQYmMhnj65d6qvJ.hJvkPWk8pqP(BYVmEePL5PZfr34OeLs2).aEVOz2twU6Lpdq2OTQl()
                    case 1702: nh7NGNIPLWqtPPp9 = try SFFxQYmMhnj65d6qvJ.hJvkPWk8pqP(BYVmEePL5PZfr34OeLs2).d6Tv9ijgWIWC()
                    case 1703: xaT50RZqYbVK = try SFFxQYmMhnj65d6qvJ.hJvkPWk8pqP(BYVmEePL5PZfr34OeLs2).d6Tv9ijgWIWC()
                    case 1712:
                        let erZMPg2amOOF0Q2Fsz8 = try SFFxQYmMhnj65d6qvJ.hJvkPWk8pqP(BYVmEePL5PZfr34OeLs2)
                        guard erZMPg2amOOF0Q2Fsz8.hRD6Cdf3vJBiEGB == 0x16 else { throw rM8tgJVw3GZWubbqQu3P.NKwNztQSeFJ7xPg }
                        // Apple can include an empty cancellation date on an uncanceled transaction.
                        kOQVvLHz7h = !erZMPg2amOOF0Q2Fsz8.fgAH3oWhKnaV42k.isEmpty
                    default: break // original_transaction_id never substitutes for transaction_id.
                    }
                }
                if !kOQVvLHz7h, k1yYoQDt4J == JlLpvTDq0KtYujjgyJKl,
                   nh7NGNIPLWqtPPp9 == LHxszBqZp6Rj, xaT50RZqYbVK == EKPrQzR2GHidX0P3Q { return true }
            }
        } catch { return false }
        return false
    }

    private static func yVxud3n9qnIjTyaDnDw(_ yfEVIAyd9T3C: [UInt8]) throws -> [(Int, [UInt8])] {
        let JWW0fUCOgqQh = try SFFxQYmMhnj65d6qvJ.hJvkPWk8pqP(yfEVIAyd9T3C)
        guard JWW0fUCOgqQh.hRD6Cdf3vJBiEGB == 0x31 else { throw rM8tgJVw3GZWubbqQu3P.NKwNztQSeFJ7xPg }
        return try JWW0fUCOgqQh.ErLC2AnE9().map { WLNg5M3i9GGTpwG in
            guard WLNg5M3i9GGTpwG.hRD6Cdf3vJBiEGB == 0x30 else { throw rM8tgJVw3GZWubbqQu3P.NKwNztQSeFJ7xPg }
            let acTymuWu8 = try WLNg5M3i9GGTpwG.ErLC2AnE9()
            guard acTymuWu8.count == 3, acTymuWu8[1].hRD6Cdf3vJBiEGB == 0x02, acTymuWu8[2].hRD6Cdf3vJBiEGB == 0x04 else { throw rM8tgJVw3GZWubbqQu3P.NKwNztQSeFJ7xPg }
            _ = try acTymuWu8[1].aEVOz2twU6Lpdq2OTQl()
            return (try acTymuWu8[0].aEVOz2twU6Lpdq2OTQl(), acTymuWu8[2].fgAH3oWhKnaV42k)
        }
    }
}

private enum rM8tgJVw3GZWubbqQu3P: Error { case NKwNztQSeFJ7xPg }

private struct SFFxQYmMhnj65d6qvJ {
    let hRD6Cdf3vJBiEGB: UInt8
    let fgAH3oWhKnaV42k: [UInt8]

    static func hJvkPWk8pqP(_ bd9oAVHaEIOZ99c: [UInt8]) throws -> SFFxQYmMhnj65d6qvJ {
        var OhScx2UvgzcPl4 = 0
        let qAZeQSUfJLg0pD5 = try vasLwBwF5LVTPLUZ(bd9oAVHaEIOZ99c, cursor: &OhScx2UvgzcPl4)
        guard OhScx2UvgzcPl4 == bd9oAVHaEIOZ99c.count else { throw rM8tgJVw3GZWubbqQu3P.NKwNztQSeFJ7xPg }
        return qAZeQSUfJLg0pD5
    }

    private static func vasLwBwF5LVTPLUZ(_ bd9oAVHaEIOZ99c: [UInt8], cursor OhScx2UvgzcPl4: inout Int) throws -> SFFxQYmMhnj65d6qvJ {
        guard OhScx2UvgzcPl4 >= 0, OhScx2UvgzcPl4 < bd9oAVHaEIOZ99c.count - 1 else { throw rM8tgJVw3GZWubbqQu3P.NKwNztQSeFJ7xPg }
        let zkkjViIVJNwwmjX4 = bd9oAVHaEIOZ99c[OhScx2UvgzcPl4]; OhScx2UvgzcPl4 += 1
        guard zkkjViIVJNwwmjX4 & 0x1f != 0x1f else { throw rM8tgJVw3GZWubbqQu3P.NKwNztQSeFJ7xPg }
        let maP4ByfTTCgZ = bd9oAVHaEIOZ99c[OhScx2UvgzcPl4]; OhScx2UvgzcPl4 += 1
        var jEqbgkV0piiYbXDSddaG = Int(maP4ByfTTCgZ)
        if maP4ByfTTCgZ & 0x80 != 0 {
            let FDwRHbRDu8h4qQl = Int(maP4ByfTTCgZ & 0x7f)
            guard FDwRHbRDu8h4qQl > 0, FDwRHbRDu8h4qQl <= 4, FDwRHbRDu8h4qQl <= bd9oAVHaEIOZ99c.count - OhScx2UvgzcPl4,
                  bd9oAVHaEIOZ99c[OhScx2UvgzcPl4] != 0 else { throw rM8tgJVw3GZWubbqQu3P.NKwNztQSeFJ7xPg }
            jEqbgkV0piiYbXDSddaG = 0
            for _ in 0..<FDwRHbRDu8h4qQl { jEqbgkV0piiYbXDSddaG = jEqbgkV0piiYbXDSddaG * 256 + Int(bd9oAVHaEIOZ99c[OhScx2UvgzcPl4]); OhScx2UvgzcPl4 += 1 }
            guard jEqbgkV0piiYbXDSddaG >= 128 else { throw rM8tgJVw3GZWubbqQu3P.NKwNztQSeFJ7xPg }
        }
        guard jEqbgkV0piiYbXDSddaG <= bd9oAVHaEIOZ99c.count - OhScx2UvgzcPl4 else { throw rM8tgJVw3GZWubbqQu3P.NKwNztQSeFJ7xPg }
        let kzqB1LeBAMYq = Array(bd9oAVHaEIOZ99c[OhScx2UvgzcPl4..<(OhScx2UvgzcPl4 + jEqbgkV0piiYbXDSddaG)]); OhScx2UvgzcPl4 += jEqbgkV0piiYbXDSddaG
        return SFFxQYmMhnj65d6qvJ(hRD6Cdf3vJBiEGB: zkkjViIVJNwwmjX4, fgAH3oWhKnaV42k: kzqB1LeBAMYq)
    }

    func ErLC2AnE9() throws -> [SFFxQYmMhnj65d6qvJ] {
        var qykW5hqMncsQsd8 = 0
        var eeV3TE2rdA9R1: [SFFxQYmMhnj65d6qvJ] = []
        while qykW5hqMncsQsd8 < fgAH3oWhKnaV42k.count {
            guard eeV3TE2rdA9R1.count < 20_000 else { throw rM8tgJVw3GZWubbqQu3P.NKwNztQSeFJ7xPg }
            eeV3TE2rdA9R1.append(try Self.vasLwBwF5LVTPLUZ(fgAH3oWhKnaV42k, cursor: &qykW5hqMncsQsd8))
        }
        return eeV3TE2rdA9R1
    }

    func aEVOz2twU6Lpdq2OTQl() throws -> Int {
        guard hRD6Cdf3vJBiEGB == 0x02, !fgAH3oWhKnaV42k.isEmpty, fgAH3oWhKnaV42k.count <= 4,
              fgAH3oWhKnaV42k[0] & 0x80 == 0 else { throw rM8tgJVw3GZWubbqQu3P.NKwNztQSeFJ7xPg }
        return fgAH3oWhKnaV42k.reduce(0) { $0 * 256 + Int($1) }
    }

    func d6Tv9ijgWIWC() throws -> String {
        guard hRD6Cdf3vJBiEGB == 0x0c, !fgAH3oWhKnaV42k.isEmpty, fgAH3oWhKnaV42k.count <= 4096,
              let shKpmuaA0Fgj6 = String(bytes: fgAH3oWhKnaV42k, encoding: .utf8), !shKpmuaA0Fgj6.contains("\0") else { throw rM8tgJVw3GZWubbqQu3P.NKwNztQSeFJ7xPg }
        return shKpmuaA0Fgj6
    }
}

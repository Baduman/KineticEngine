import Foundation

struct LUTParser {
    static func parse(url: URL) throws -> (size: Int, pixels: [Float]) {
        let content = try String(contentsOf: url, encoding: .utf8)
        let lines = content.components(separatedBy: .newlines)
        
        var size: Int? = nil
        var pixels: [Float] = []
        
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.hasPrefix("#") {
                continue
            }
            
            if trimmed.hasPrefix("LUT_3D_SIZE") {
                let parts = trimmed.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
                if parts.count >= 2, let parsedSize = Int(parts[1]) {
                    size = parsedSize
                }
                continue
            }
            
            if trimmed.hasPrefix("TITLE") || trimmed.hasPrefix("DOMAIN_MIN") || trimmed.hasPrefix("DOMAIN_MAX") || trimmed.hasPrefix("LUT_1D_SIZE") {
                continue
            }
            
            let parts = trimmed.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
            if parts.count >= 3 {
                if let r = Float(parts[0]), let g = Float(parts[1]), let b = Float(parts[2]) {
                    // Pad to RGBA for standard Metal texture format alignment
                    pixels.append(r)
                    pixels.append(g)
                    pixels.append(b)
                    pixels.append(1.0)
                }
            }
        }
        
        guard let finalSize = size else {
            throw NSError(domain: "LUTParser", code: 1, userInfo: [NSLocalizedDescriptionKey: "LUT_3D_SIZE missing in .cube file"])
        }
        
        let expectedCount = finalSize * finalSize * finalSize * 4
        if pixels.count != expectedCount {
            throw NSError(domain: "LUTParser", code: 2, userInfo: [NSLocalizedDescriptionKey: "Incorrect number of pixels in .cube file: got \(pixels.count / 4), expected \(finalSize * finalSize * finalSize)"])
        }
        
        return (finalSize, pixels)
    }
}

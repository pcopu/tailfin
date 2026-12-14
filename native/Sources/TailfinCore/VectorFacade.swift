import Foundation

/// The original mapped colour encoding from roof-detail.ts. Tag values and
/// the seeded fallback remain per footprint; no color is guessed for an unknown tag.
public enum VectorFacade {
    private static let paints:[String:Int]=[
        "beige":0xddd3b3,"white":0xe5e5de,"brown":0x80553c,"red":0xa85846,"silver":0xcbd0d2,
        "black":0x25292b,"blue":0x527096,"green":0x55816e,"gray":0x868888,"grey":0x868888,
        "orange":0xc17e4b,"yellow":0xdcc788
    ]

    public static func style(_ color:String?,seed:Double)->Double {
        guard let color else {return seed}
        let key=color.trimmingCharacters(in:.whitespacesAndNewlines.union(CharacterSet(charactersIn:"\u{FEFF}"))).lowercased()
        if let paint=paints[key] {return -Double(paint+1)}
        let text=Array(key.utf8)
        guard text.count==7,text[0]==35,
              text.dropFirst().allSatisfy({(48...57).contains($0)||(97...102).contains($0)}),
              let paint=Int(key.dropFirst(),radix:16) else {return seed}
        return -Double(paint+1)
    }
}

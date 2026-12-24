import Foundation

/// Local, authored answer for exercising the floating renderer without a model.
enum Saturn {
    static func drawing(hindi: Bool) -> [[String]] {
        let title = hindi ? "शनि ग्रह" : "Saturn"
        let material = hindi ? "बर्फ़ और चट्टान" : "Ice and rock"
        let moon = hindi ? "टाइटन" : "Titan"
        return [
            [
                "root = Stack([system])",
                #"system = Figure("\#(title)", [planet, rings, outer, inner, gap, titan, moonLabel])"#,
                #"planet = Sphere(0.85, [0,0,0], "paint:#EDBC79", {scale: [1,0.90,1]})"#,
            ],
            [
                #"rings = Torus(1.32, 0.145, [0,0,0], "paint:#DCC19C", {scale:[1,0.09,1]})"#,
                #"outer = Torus(1.62, 0.105, [0,0,0], "paint:#ADB4BF", {scale:[1,0.09,1]})"#,
                #"inner = Torus(1.08, 0.075, [0,0,0], "paint:#938578", {scale:[1,0.12,1]})"#,
                #"gap = Label(rings, "\#(material)", {side:"left", tone:"sky"})"#,
            ],
            [
                #"titan = Sphere(0.13, [1.98,0.66,0.1], "paint:#FFA843")"#,
                #"moonLabel = Label(titan, "\#(moon)", {side:"right", tone:"peach"})"#,
            ],
        ]
    }

    static func narration(hindi: Bool) -> [String] {
        if hindi {
            return [
                "यह शनि ग्रह है। तेज़ी से घूमने की वजह से यह ध्रुवों पर थोड़ा चपटा है।",
                "इसके छल्लों में बर्फ़ और चट्टान के अनगिनत छोटे टुकड़े हैं।",
                "यह टाइटन है, शनि का सबसे बड़ा चाँद। यहाँ दूरियाँ असली अनुपात में नहीं हैं।",
            ]
        }
        return [
            "This is Saturn. Its fast rotation flattens it slightly at the poles.",
            "Its rings are made of countless pieces of ice and rock.",
            "This is Titan, Saturn’s largest moon. The distances here are illustrative.",
        ]
    }
}

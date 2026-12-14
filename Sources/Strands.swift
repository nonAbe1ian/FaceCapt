import Foundation

/// Joint lengths and lever arms are in the 1216 x 1293 drawing, y down.
/// Each segment has one signed angular state. The art limits below specify
/// the useful tip travel, independent of how many output frames are requested.
struct Joint {
    let channel:Axis
    let length, stiffness, drag, travel:Double
    init(_ output:Axis,_ length:Double,_ rate:Double,_ damping:Double,_ travel:Double) {
        self.channel=output
        self.length=length
        self.stiffness=rate*rate
        self.drag=2*damping*sqrt(stiffness+Strand.gravity/length)
        self.travel=travel
    }
}

struct Strand {
    static let gravity=9300.0
    let root:Joint
    let tip:Joint?
    let anchor:SIMD2<Double>
    let gain:Double
    let tilt:Double
    let mass:Double
    init(_ origin:SIMD2<Double>,_ gain:Double,_ tilt:Double,_ joint:Joint,_ tip:Joint?=nil,_ mass:Double=0.28) {
        self.root=joint; self.tip=tip; self.anchor=origin
        self.gain=gain; self.tilt=tilt; self.mass=mass
    }

    // Negative travel maps upward standing fibres to the opposite angular sign.
    static let rig:[Strand] = [
        Strand([588,313],0.74,-0.34,Joint(.fringe,178,20,0.66,4.2)),
        Strand([486,144],1.19, 0.15,Joint(.antenna,112,11.7,0.47,10),Joint(.antennaEnd,94,8.4,0.39,11),0.16),
        Strand([458,262],0.75,-0.18,Joint(.fringeR,142,18,0.60,5),Joint(.templeR,166,10.3,0.51,8),0.20),
        Strand([765,258],0.75,-0.18,Joint(.fringeL,142,18,0.60,5),Joint(.templeL,166,10.3,0.51,8),0.20),
        Strand([467,569],1.06,-0.18,Joint(.curl,162,11,0.49,8.5),Joint(.tipR,177,5.4,0.41,12)),
        Strand([766,566],1.06,-0.18,Joint(.ringL,162,11,0.49,8.5),Joint(.tipL,177,5.4,0.41,12)),
        Strand([827,270],0.75,-0.13,Joint(.ribbon,157,16,0.57,-11),Joint(.tail,232,7.2,0.41,14),0.21),
        Strand([815,237],0.79,0.08,Joint(.plume,174,13.2,0.52,12)),
        Strand([620,438],0.81,-0.21,Joint(.rear,278,8.2,0.64,12),Joint(.ends,315,4.8,0.52,15),0.32),
        Strand([378,531],0.96,-0.19,Joint(.waveR,254,8.9,0.55,12),Joint(.flowR,298,4.9,0.43,17),0.26),
        Strand([861,526],0.96,-0.19,Joint(.waveL,254,8.9,0.55,12),Joint(.flowL,298,4.9,0.43,17),0.26),
        Strand([345,539],1.14,-0.24,Joint(.fibreR,192,11.2,0.43,10),Joint(.loopR,250,6.3,0.42,14),0.19),
        Strand([898,540],1.14,-0.24,Joint(.fibreL,192,11.2,0.43,10),Joint(.loopL,250,6.3,0.42,14),0.19),
        Strand([624,774],0.23,-0.025,Joint(.pendant,45,7.2,0.49,6.1)),
        Strand([625,819],0.17,-0.026,Joint(.crystal,76,6.5,0.52,8.4))
    ]
}

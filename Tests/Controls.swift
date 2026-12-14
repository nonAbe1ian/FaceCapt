import Foundation
import FaceCaptKit

@main struct Controls {
    static func main() throws {
        let samples=try HandSamples()
        let fixtures:[(String,HandSign)]=[
            ("victory.jpg",.peace),("right_hands.jpg",.palm),("FingerHeartR.png",.tinyHeart),
            ("PeaceR.png",.peace),("PalmR.png",.palm),("HeartHands.png",.heart),
            ("thumb_up.jpg",.relaxed),("pointing_up.jpg",.relaxed),("fist.jpg",.relaxed),
            ("cats_and_dogs.jpg",.relaxed),("portrait.jpg",.relaxed)]
        for (file,expected) in fixtures {
            let result=HandSolver.recognize(samples[file])
            let actual=result.right == .relaxed ? result.left:result.right
            print(file,result.right.title,result.left.title)
            precondition(actual == expected && (expected != .heart || result.joined),file)
        }
        var metrics=[[String:Any]]()
        for (fps,observations) in [(15,10),(20,15),(30,20)] {
            let stream=samples.animation(fps:fps,readingFPS:observations)
            func pose(_ t:Double)->Pose {stream[Int(t*Double(fps))]}
            precondition(pose(0.12).handSignR == .relaxed)
            precondition(pose(0.42)[.liftR]>0 && pose(0.42)[.liftR]<1)
            precondition(pose(1.0).handSignR == .peace)
            precondition(pose(2.0).handSignR == .peace && pose(2.0).handSignL == .relaxed)
            precondition(pose(4.82).handSignR == .palm)
            precondition(pose(6.34).handSignR == .relaxed)
            precondition(pose(7.42).handSignL == .tinyHeart)
            precondition(pose(9.6).handSignL == .heart && pose(9.6).handSignR == .heart)
            precondition(pose(11.97)[.heartHands]==0)
            var wrong=0,peak=0.0
            for (i,p) in stream.enumerated() {
                for key in Axis.hands {
                    precondition(key.range.contains(p[key]))
                    precondition(p.reflected().reflected()[key]==p[key])
                }
                if i<fps*6 && p.handSignL != .relaxed {wrong+=1}
                if p[.heartLift]>0 {precondition(p[.liftR]==0 && p[.liftL]==0 && p[.signR]==0 && p[.signL]==0)}
                if i>0 {
                    for key in [Axis.liftR,.liftL,.heartLift] {peak=max(peak,abs(p[key]-stream[i-1][key]))}
                    if p.handSignR != stream[i-1].handSignR && p.handSignR != .relaxed {
                        precondition(p[.liftR]<0.12 && p[.heartLift]<0.12)
                    }
                }
            }
            precondition(wrong==0 && peak<0.37)
            var first=HandSolver()
            for j in 0...fps {
                var p=Pose()
                let t=Double(j)/Double(fps)
                first.observe(samples["HeartHands.png"],now:t)
                first.apply(&p,now:t)
                if j==fps {precondition(p[.heartLift]==1,"Join from rest")}
            }
            // An unknown (closed-fist) sign must still be able to move one
            // *explicitly* bound arm across the center without hand swapping.
            var axisRanges=[[Double]]()
            for left in [true,false] {
                var solver=HandSolver(binding:HandBinding(imageLeft:left,sign:.tinyHeart))
                var values=[Double]()
                var previous=Pose()
                for i in 0...fps*4 {
                    let t=Double(i)/Double(fps)
                    let center=0.5+0.29*sin(t*3.1)
                    let input=samples.at(i%3==0 ? "victory.jpg":"fist.jpg",center,0.48+0.17*cos(3*t))
                    let hidden=(1.25..<1.42).contains(t) || t>=3.0
                    solver.observe(hidden ? []:input,now:t)
                    var p=Pose()
                    solver.apply(&p,now:t)
                    precondition(p[left ? .liftL:.liftR]==0)
                    if t>0.65 && t<3.0 {
                        precondition((left ? p.handSignR:p.handSignL) == .tinyHeart)
                        precondition(p[left ? .liftR:.liftL]>0.99)
                        values.append(p[left ? .armXR:.armXL])
                    }
                    previous=p
                }
                precondition(previous.handSignR == .relaxed && previous.handSignL == .relaxed)
                precondition(values.min()! < -0.85 && values.max()! > 0.85)
                axisRanges.append([values.min()!,values.max()!])
            }
            let row:[String:Any]=["fps":fps,"handUpdatesPerSecond":observations,
                "peakLiftChangePerFrame":peak,"wrongSide":wrong,"fixedArmXBounds":axisRanges]
            print(row);metrics.append(row)
        }
        // Test interruptions before the current expression completes.
        var motion=MoodMotion()
        var source=Pose()
        source[.open]=0.42;source[.yaw]=19;source[.eyeL]=0;source[.eyeX]=0.15
        source.setHands(right:.peace,left:.tinyHeart)
        var discontinuity=0.0
        for i in 0...299 {
            let time=Double(i)*0.083
            let before=motion.apply(to:source,now:time,live:true)
            motion.select(Mood(rawValue:i%10)!,now:time)
            let at=motion.apply(to:source,now:time,live:true)
            for a in Axis.allCases {
                discontinuity=max(discontinuity,abs(at[a]-before[a]))
                precondition(a.range.contains(at[a]))
            }
            for a in Axis.hands+[.open,.yaw,.eyeL] {precondition(at[a]==source[a])}
        }
        precondition(discontinuity<0.0001)
        motion.select(.natural,now:30)
        let reset=motion.apply(to:source,now:30.26,live:true)
        precondition(Axis.allCases.allSatisfy {reset[$0]==source[$0]})
        let data:[String:Any]=["rates":metrics,"firstGestureHeart":true,"fixedArmTracksUnclassifiedPalm":true,
            "expressionSwitches":300,"maxSwitchDiscontinuity":discontinuity,
            "fixtures":fixtures.count,"input":"Offline 21-point Vision fixtures, deterministic palm paths", "pass":true]
        try JSONSerialization.data(withJSONObject:data,options:[.prettyPrinted,.sortedKeys])
            .write(to:URL(fileURLWithPath:"Review/Controls.json"),options:.atomic)
        print("PASS")
    }
}

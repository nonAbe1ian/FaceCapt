import Foundation

typealias MetadataSink=(String,[String:Any]) throws -> Void
extension Puppet {
    func writeDisplay(using save:MetadataSink) throws {
        let categories:[(String,String,[Axis])]=[
            ("Head","头部",[.yaw,.pitch,.roll]),
            ("Eyes","眼神与眉毛",[.eyeL,.eyeR,.eyeX,.eyeY,.browL,.browR,.slant]),
            ("Lips","口型与腮红",[.open,.form,.purse,.blush,.smirk]),
            ("Hair","额发与鬓发",[.fringe,.fringeR,.fringeL,.templeR,.templeL,.antenna,.antennaEnd]),
            ("Curls","螺旋卷与底发",[.curl,.tipR,.ringL,.tipL,.rear,.ends]),
            ("Waves","长发",[.waveR,.flowR,.waveL,.flowL,.fibreR,.loopR,.fibreL,.loopL]),
            ("Hands","手势与手臂",Axis.hands),
            ("Jewels","飘带与挂件",[.ribbon,.plume,.tail,.pendant,.crystal])]
        let groups=categories.map { ["Id":"ParamGroup"+$0.0,"GroupId":"","Name":$0.1] }
        let display=categories.flatMap { section in
            section.2.map { ["Id":$0.rawValue,"GroupId":"ParamGroup"+section.0,"Name":$0.title] }
        }
        precondition(Set(display.compactMap { $0["Id"] })==Set(Axis.allCases.map(\.rawValue)))
        let labels:[Group:String]=[.back:"后发与发顶",.head:"脸部与腮红",.eyes:"眼睛",.brows:"眉毛",
                                  .lips:"嘴唇",.bangs:"刘海与鬓发",.curls:"卷发",.body:"肩颈与衣装",
                                  .arms:"手臂与袖口",.dress:"腰部与裙摆",.fingers:"手势",
                                  .neck:"颌下阴影",.bow:"蝴蝶结与飘带",.gems:"项坠与水晶"]
        try save("Denia.cdi3.json",["Version":3,"Parameters":display,"ParameterGroups":groups,
                    "Parts":Group.allCases.map { ["Id":$0.rawValue,"Name":labels[$0]!] }])
    }

    /// Portable particle-chain approximation for external hosts. The native
    /// solver integrates the actual coupled joints and does not apply this twice.
    func writeDynamics(using save:MetadataSink) throws {
        var settings=[[String:Any]](),dictionary=[[String:String]]()
        var links=0, inputs=0
        for (index,chain) in Strand.rig.enumerated() {
            let id="PhysicsSetting\(index+1)"
            let name=chain.root.channel.title
            dictionary.append(["Id":id,"Name":name])
            let norm=["Minimum":-10,"Default":0,"Maximum":10]
            let joints=[chain.root,chain.tip].compactMap { $0 }
            let drivers:[(Axis,String,Double)]=[(.yaw,"X",45),(.pitch,"Y",15),(.roll,"Angle",40)]
            let src:[[String:Any]]=drivers.map { axis,kind,weight in
                ["Source":["Target":"Parameter","Id":axis.rawValue],"Weight":weight,
                 "Type":kind,"Reflect":kind=="Angle" && chain.tilt>0]
            }
            var nodes:[[String:Any]]=[["Position":["X":0,"Y":0],"Mobility":1,"Delay":1,"Acceleration":1,"Radius":0]]
            var dest=[[String:Any]]()
            var distance=0.0
            for (j,a) in joints.enumerated() {
                let r=a.length/19
                distance+=r
                let mobility=clamp(0.96-a.drag/51,0.38,0.9)
                let delay=clamp(0.96-sqrt(a.stiffness)/33,0.26,0.93)
                nodes.append(["Position":["X":0.0,"Y":distance],"Radius":r,"Mobility":mobility,
                              "Delay":delay,"Acceleration":1.0+0.35*chain.gain])
                let scale=clamp(a.length/abs(a.travel)*0.22*chain.gain,0.45,4.2)
                dest.append(["Destination":["Target":"Parameter","Id":a.channel.rawValue],
                             "VertexIndex":j+1,"Scale":scale,"Weight":100,"Type":"Angle","Reflect":a.travel<0])
            }
            inputs += src.count
            links += joints.count
            settings.append(["Id":id,"Input":src,"Output":dest,"Vertices":nodes,
                             "Normalization":["Position":norm,"Angle":norm]])
        }
        let meta:[String:Any]=["PhysicsSettingCount":settings.count,"TotalInputCount":inputs,
           "TotalOutputCount":links,"VertexCount":links+settings.count,"Fps":30,
           "EffectiveForces":["Gravity":["X":0,"Y":-1],"Wind":["X":0,"Y":0]],
           "PhysicsDictionary":dictionary]
        try save("Denia.physics3.json",["Version":3,"Meta":meta,"PhysicsSettings":settings])
    }
}

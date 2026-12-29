// What the web's fake group host answers (`scripts/preview/groups.mjs`), run in
// Node over the fixture's own spaces (`fixture.mjs#buildSpaceFixture`,
// `shoot.mjs#makeSpaceRepo`) with its clock at the moment named, in London.
// A helper of `PreviewGroupHostTests`, not a suite.
//
// Each line is one request: the route, what it was sent (`read` is
// `/spaces/read`), the status, and the answer's `data`, or its words and code
// where it was refused. A read's rows are repo, collection, key and value.
// `<longrun>` is that group's DID, `<jo>` that member's, `<me>` the account's;
// `CID` stands for every CID and `MADE` for a key the host chose.

enum PreviewGroupAnswers {
    /// Signed in as no group: what anyone may ask, and what waits for a session.
    static let aStranger = #"""
        ["host",{},200,{"url":"https://groups.test","host":"groups.test","did":"did:web:groups.test","domains":[".groups.test"]}]
        ["resolve",{"group":"<longrun>"},200,{"did":"<longrun>","handle":"longrun.groups.test","host":"https://groups.test","hostDid":"did:web:groups.test"}]
        ["resolve",{"group":"<walkers>"},200,{"did":"<walkers>","handle":"walkers.groups.test","host":"https://groups.test","hostDid":"did:web:groups.test"}]
        ["resolve",{"group":"<swimmers>"},200,{"did":"<swimmers>","handle":"swim.groups.test","host":"https://groups.test","hostDid":"did:web:groups.test"}]
        ["resolve",{"group":"<closed>"},200,{"did":"<closed>","handle":"closed.groups.test","host":"https://groups.test","hostDid":"did:web:groups.test"}]
        ["resolve",{"group":"<track>"},200,{"did":"<track>","handle":"track.groups.test","host":"https://groups.test","hostDid":"did:web:groups.test"}]
        ["resolve",{"group":"longrun.groups.test"},200,{"did":"<longrun>","handle":"longrun.groups.test","host":"https://groups.test","hostDid":"did:web:groups.test"}]
        ["resolve",{"group":"@Track.groups.test"},200,{"did":"<track>","handle":"track.groups.test","host":"https://groups.test","hostDid":"did:web:groups.test"}]
        ["resolve",{"group":"nobody.groups.test"},404,["That group could not be found","GroupNotFound"]]
        ["session",{"group":"<longrun>"},200,{"signedIn":false,"scope":null}]
        ["act",{"group":"<longrun>","method":"org.atgrp.listJoinRequests"},401,["Sign in as the group to do this","GROUP_SESSION_MISSING"]]
        ["act",{"group":"did:plc:nobody","method":"org.atgrp.listJoinRequests"},404,["That group could not be found","GroupNotFound"]]
        ["login",{"group":"nobody.groups.test"},404,["That group could not be found","GroupNotFound"]]
        ["login",{"group":"<longrun>"},200,{"group":"<longrun>"}]
        ["session",{"group":"<longrun>"},200,{"signedIn":true,"scope":"atproto include:org.atgrp.authManageAdmin"}]
        ["session",{"group":"<walkers>"},200,{"signedIn":false,"scope":null}]
        ["act",{"group":"<longrun>","method":"org.atgrp.listJoinRequests"},200,{"requests":[{"member":"<jo>","message":"Training for my first half marathon.","createdAt":"2026-10-17T17:20:00.000Z"}]}]
        ["act",{"group":"<walkers>","method":"org.atgrp.listJoinRequests"},401,["Sign in as the group to do this","GROUP_SESSION_MISSING"]]
        ["logout",{"group":"<longrun>"},200,{"signedIn":false}]
        ["session",{"group":"<longrun>"},200,{"signedIn":false,"scope":null}]
        ["act",{"group":"<longrun>","method":"com.atproto.server.getSession"},401,["Sign in as the group to do this","GROUP_SESSION_MISSING"]]
        """#

    /// As Saturday Long Run, from the start (`--group-session`).
    static let asTheGroup = #"""
        ["act",{"group":"<longrun>","method":"com.atproto.server.getSession"},200,{"did":"<longrun>","handle":"longrun.groups.test","active":true}]
        ["act",{"group":"<longrun>","method":"org.atgrp.listJoinRequests"},200,{"requests":[{"member":"<jo>","message":"Training for my first half marathon.","createdAt":"2026-10-17T17:20:00.000Z"}]}]
        ["act",{"group":"<longrun>","method":"org.atgrp.denyJoinRequest","input":{"member":"<jo>"}},200,{}]
        ["act",{"group":"<longrun>","method":"org.atgrp.listJoinRequests"},200,{"requests":[]}]
        ["act",{"group":"<longrun>","method":"com.atproto.space.putRecord","input":{"space":"at:space/<longrun>/org.atgrp.meta/self","repo":"<longrun>","collection":"org.atgrp.about","rkey":"self","record":{"$type":"org.atgrp.about","displayName":"Sunday Long Run","description":"Later in the day."}}},200,{"uri":"at:space/<longrun>/org.atgrp.meta/self/<longrun>/org.atgrp.about/self","cid":"CID","validationStatus":"valid"}]
        ["act",{"group":"<longrun>","method":"com.atproto.space.putRecord","input":{"space":"at:space/<longrun>/org.atgrp.meta/self","repo":"<longrun>","collection":"org.atgrp.config","rkey":"self","record":{"$type":"org.atgrp.config","joinPolicy":"invite"}}},200,{"uri":"at:space/<longrun>/org.atgrp.meta/self/<longrun>/org.atgrp.config/self","cid":"CID","validationStatus":"valid"}]
        ["act",{"group":"<longrun>","method":"com.atproto.space.putRecord","input":{"space":"at:space/<longrun>/org.atgrp.members/self","repo":"<longrun>","collection":"org.atgrp.rule","rkey":"3mtjjjjjjjj2a","record":{"$type":"org.atgrp.rule","title":"Lights after dark","order":3}}},200,{"uri":"at:space/<longrun>/org.atgrp.members/self/<longrun>/org.atgrp.rule/3mtjjjjjjjj2a","cid":"CID","validationStatus":"valid"}]
        ["act",{"group":"<longrun>","method":"com.atproto.space.putRecord","input":{"space":"at:space/<longrun>/org.atgrp.members/self","repo":"<longrun>","collection":"org.atgrp.role","rkey":"route-lead","record":{"$type":"org.atgrp.role","name":"Route lead","permissions":[],"canAssign":[]}}},200,{"uri":"at:space/<longrun>/org.atgrp.members/self/<longrun>/org.atgrp.role/route-lead","cid":"CID","validationStatus":"valid"}]
        ["act",{"group":"<longrun>","method":"com.atproto.space.putRecord","input":{"space":"at:space/<longrun>/org.atgrp.members/self","repo":"<longrun>","collection":"org.atgrp.membership","rkey":"<jo>","record":{"$type":"org.atgrp.membership","roles":["member"],"createdAt":"2026-10-18T19:20:00.000Z"}}},200,{"uri":"at:space/<longrun>/org.atgrp.members/self/<longrun>/org.atgrp.membership/<jo>","cid":"CID","validationStatus":"valid"}]
        ["act",{"group":"<longrun>","method":"com.atproto.space.deleteRecord","input":{"space":"at:space/<longrun>/org.atgrp.members/self","repo":"<longrun>","collection":"org.atgrp.role","rkey":"pacer"}},200,{}]
        ["read",{"space":"at:space/<longrun>/org.atgrp.meta/self","collections":["org.atgrp.about","org.atgrp.config"]},200,{"records":[["<longrun>","org.atgrp.about","self",{"$type":"org.atgrp.about","displayName":"Sunday Long Run","description":"Later in the day."}],["<longrun>","org.atgrp.config","self",{"$type":"org.atgrp.config","joinPolicy":"invite"}]],"members":["<longrun>"]}]
        ["read",{"space":"at:space/<longrun>/org.atgrp.members/self","collections":["org.atgrp.role","org.atgrp.rule"]},200,{"records":[["<longrun>","org.atgrp.role","admin",{"$type":"org.atgrp.role","permissions":["include:org.atgrp.authManageAdmin","space:*?collection=com.atproto.label.record","space:*?manage=update","space:*?manage=create&manage=delete"],"canAssign":["*"]}],["<longrun>","org.atgrp.role","member",{"$type":"org.atgrp.role","default":true,"permissions":[]}],["<longrun>","org.atgrp.role","route-lead",{"$type":"org.atgrp.role","name":"Route lead","permissions":[],"canAssign":[]}],["<longrun>","org.atgrp.rule","3mtgekh4l22k2",{"$type":"org.atgrp.rule","title":"Log real miles","text":"Only what you ran or walked.","order":1}],["<longrun>","org.atgrp.rule","3mtghvqdu22k2",{"$type":"org.atgrp.rule","title":"Be kind on the board","text":"Everyone’s long run is long.","order":2}],["<longrun>","org.atgrp.rule","3mtjjjjjjjj2a",{"$type":"org.atgrp.rule","title":"Lights after dark","order":3}]],"members":["<longrun>","<me>","<imani>","<rowan>"]}]
        ["read",{"space":"at:space/<longrun>/org.atgrp.members/self","collections":["org.atgrp.membership"]},200,{"records":[["<longrun>","org.atgrp.membership","<me>",{"$type":"org.atgrp.membership","roles":["member","admin"],"createdAt":"2026-08-19T08:00:00.000Z"}],["<longrun>","org.atgrp.membership","<imani>",{"$type":"org.atgrp.membership","roles":["member"],"createdAt":"2026-09-08T08:00:00.000Z"}],["<longrun>","org.atgrp.membership","<jo>",{"$type":"org.atgrp.membership","roles":["member"],"createdAt":"2026-10-18T19:20:00.000Z"}],["<longrun>","org.atgrp.membership","<rowan>",{"$type":"org.atgrp.membership","roles":["member","pacer"],"createdAt":"2026-08-21T08:00:00.000Z"}],["<longrun>","org.atgrp.membership","<sam>",{"$type":"org.atgrp.membership","roles":["member"],"createdAt":"2026-10-16T08:00:00.000Z"}]],"members":["<longrun>","<me>","<imani>","<rowan>"]}]
        ["act",{"group":"<longrun>","method":"com.atproto.space.createRecord","input":{"space":"at:space/<jo>/org.atgrp.inbox/self","repo":"<longrun>","collection":"org.atgrp.invite","rkey":"3mtjjjjjjjj2b","record":{"$type":"org.atgrp.invite","message":"Come on Saturday.","createdAt":"2026-10-18T19:20:00.000Z"}}},200,{"uri":"at:space/<jo>/org.atgrp.inbox/self/<longrun>/org.atgrp.invite/3mtjjjjjjjj2b","cid":"CID","validationStatus":"valid"}]
        ["rpc",{"method":"org.atgrp.internal.listInvites","group":"<longrun>","input":{"group":"<longrun>"}},200,{"invites":[{"uri":"at:space/<jo>/org.atgrp.inbox/self/<longrun>/org.atgrp.invite/3mtjjjjjjjj2b","invitee":"<jo>","message":"Come on Saturday.","createdAt":"2026-10-18T19:20:00.000Z"},{"uri":"at:space/<kai>/org.atgrp.inbox/self/<longrun>/org.atgrp.invite/3mxz2g5od22k2","invitee":"<kai>","message":"Saturday 7am at the bridge.","createdAt":"2026-10-16T17:00:00.000Z"}]}]
        ["act",{"group":"<longrun>","method":"com.atproto.space.deleteRecord","input":{"space":"at:space/<jo>/org.atgrp.inbox/self","repo":"<longrun>","collection":"org.atgrp.invite","rkey":"3mtjjjjjjjj2b"}},200,{}]
        ["rpc",{"method":"org.atgrp.internal.listInvites","group":"<longrun>","input":{"group":"<longrun>"}},200,{"invites":[{"uri":"at:space/<kai>/org.atgrp.inbox/self/<longrun>/org.atgrp.invite/3mxz2g5od22k2","invitee":"<kai>","message":"Saturday 7am at the bridge.","createdAt":"2026-10-16T17:00:00.000Z"}]}]
        ["act",{"group":"<longrun>","method":"com.atproto.space.createSpace","input":{"spaceType":"app.ethogram.group","skey":"3mtjjjjjjjj22","policy":{"$type":"org.atgrp.policy","grants":[{"role":"member","read":true,"write":true}]}}},200,{"space":"at:space/<longrun>/app.ethogram.group/3mtjjjjjjjj22"}]
        ["read",{"space":"at:space/<longrun>/org.atgrp.members/self","collections":["org.atgrp.space"]},200,{"records":[["<longrun>","org.atgrp.space","MADE",{"$type":"org.atgrp.space","space":"at:space/<longrun>/app.ethogram.group/3mtjjjjjjjj22","createdAt":"2026-10-18T19:20:00.000Z"}],["<longrun>","org.atgrp.space","3mtiro3e222k2",{"$type":"org.atgrp.space","space":"at:space/<longrun>/app.ethogram.group/3mtiro3e222k2","createdAt":"2026-08-20T08:00:00.000Z"}]],"members":["<longrun>","<me>","<imani>","<rowan>"]}]
        ["act",{"group":"<longrun>","method":"com.atproto.space.getSpace","params":{"space":"at:space/<longrun>/org.atgrp.meta/self"}},200,{"space":"at:space/<longrun>/org.atgrp.meta/self","policy":{"$type":"org.atgrp.policy","publicRead":true,"grants":[{"role":"member","read":true}]}}]
        ["act",{"group":"<longrun>","method":"com.atproto.space.getSpace","params":{"space":"at:space/<longrun>/org.atgrp.members/self"}},200,{"space":"at:space/<longrun>/org.atgrp.members/self","policy":{"$type":"org.atgrp.policy","grants":[{"role":"member","read":true,"write":true}]}}]
        ["act",{"group":"<longrun>","method":"com.atproto.space.getSpace","params":{"space":"at:space/<longrun>/app.ethogram.group/3mtjjjjjjjj22"}},200,{"space":"at:space/<longrun>/app.ethogram.group/3mtjjjjjjjj22","policy":{"$type":"org.atgrp.policy","grants":[{"role":"member","read":true,"write":true}]}}]
        ["act",{"group":"<longrun>","method":"com.atproto.space.updateSpace","input":{"space":"at:space/<longrun>/org.atgrp.meta/self","policy":{"$type":"org.atgrp.policy","publicRead":false,"grants":[{"role":"member","read":true}]}}},200,{}]
        ["act",{"group":"<longrun>","method":"com.atproto.space.getSpace","params":{"space":"at:space/<longrun>/org.atgrp.meta/self"}},200,{"space":"at:space/<longrun>/org.atgrp.meta/self","policy":{"$type":"org.atgrp.policy","publicRead":false,"grants":[{"role":"member","read":true}]}}]
        ["act",{"group":"<longrun>","method":"com.atproto.space.updateSpace","input":{"space":"at:space/<longrun>/org.atgrp.meta/self","policy":{"$type":"com.atproto.memberspace.policy"}}},400,["Unsupported policy","UnsupportedPolicy"]]
        ["act",{"group":"<longrun>","method":"com.atproto.repo.getRecord","params":{"repo":"<longrun>","collection":"org.atgrp.declaration","rkey":"self"}},400,["Could not locate record","RecordNotFound"]]
        ["act",{"group":"<longrun>","method":"com.atproto.repo.putRecord","input":{"repo":"<longrun>","collection":"org.atgrp.declaration","rkey":"self","record":{"$type":"org.atgrp.declaration"}}},200,{"uri":"at://<longrun>/org.atgrp.declaration/self","cid":"CID"}]
        ["act",{"group":"<longrun>","method":"com.atproto.repo.getRecord","params":{"repo":"<longrun>","collection":"org.atgrp.declaration","rkey":"self"}},200,{"uri":"at://<longrun>/org.atgrp.declaration/self","value":{"$type":"org.atgrp.declaration"}}]
        ["act",{"group":"<longrun>","method":"com.atproto.repo.deleteRecord","input":{"repo":"<longrun>","collection":"org.atgrp.declaration","rkey":"self"}},200,{}]
        ["act",{"group":"<longrun>","method":"com.atproto.repo.getRecord","params":{"repo":"<longrun>","collection":"org.atgrp.declaration","rkey":"self"}},400,["Could not locate record","RecordNotFound"]]
        ["act",{"group":"<longrun>","method":"app.bsky.feed.getTimeline"},400,["Not a method the app calls as a group: app.bsky.feed.getTimeline","InvalidRequest"]]
        """#

    /// As the person: joining, asking, leaving, starting a group and deleting one.
    static let asThePerson = #"""
        ["rpc",{"method":"org.atgrp.internal.getActorInvites","input":{}},200,{"invites":[{"group":{"did":"<walkers>","handle":"walkers.groups.test","displayName":"Riverside Walkers"},"message":"We walk at noon. Come along.","createdAt":"2026-10-17T11:00:00.000Z"}]}]
        ["rpc",{"method":"org.atgrp.internal.getGroup","group":"<longrun>","input":{"group":"<longrun>"}},200,{"group":{"did":"<longrun>","handle":"longrun.groups.test","viewer":{"member":true,"grantable":[{"scope":"include:org.atgrp.authManageAdmin"},{"scope":"include:org.atgrp.authManageBasic"},{"scope":"include:org.atgrp.authManageMembers"},{"scope":"include:org.atgrp.authModerate"},{"scope":"space:org.atgrp.members?skey=self&collection=org.atgrp.membership&action=create"},{"scope":"space:org.atgrp.inbox?authority=*&skey=self&collection=org.atgrp.invite&action=read_self&action=create&action=update&action=delete"},{"scope":"space:*?manage=create&manage=delete"},{"scope":"space:*?manage=update"}]}}}]
        ["rpc",{"method":"org.atgrp.internal.getGroup","group":"<walkers>","input":{"group":"<walkers>"}},200,{"group":{"did":"<walkers>","handle":"walkers.groups.test","viewer":{"member":false,"grantable":[]}}}]
        ["read",{"space":"at:space/<walkers>/org.atgrp.members/self","collections":["org.atgrp.membership"]},403,["Not authorized to read this space","NotAuthorized"]]
        ["rpc",{"method":"org.atgrp.requestJoin","group":"<walkers>","input":{"group":"<walkers>"}},200,{"status":"admitted","membership":{"uri":"at:space/<walkers>/org.atgrp.members/self/<walkers>/org.atgrp.membership/<me>","cid":"CID"}}]
        ["rpc",{"method":"org.atgrp.internal.getActorInvites","input":{}},200,{"invites":[]}]
        ["read",{"space":"at:space/<walkers>/org.atgrp.members/self","collections":["org.atgrp.membership"]},200,{"records":[["<walkers>","org.atgrp.membership","<me>",{"$type":"org.atgrp.membership","roles":["member"],"createdAt":"2026-10-18T19:20:00.000Z"}],["<walkers>","org.atgrp.membership","<imani>",{"$type":"org.atgrp.membership","roles":["member","admin"],"createdAt":"2026-07-20T08:00:00.000Z"}]],"members":["<walkers>","<imani>"]}]
        ["rpc",{"method":"org.atgrp.internal.getGroup","group":"<walkers>","input":{"group":"<walkers>"}},200,{"group":{"did":"<walkers>","handle":"walkers.groups.test","viewer":{"member":true,"grantable":[]}}}]
        ["rpc",{"method":"org.atgrp.leaveGroup","group":"<walkers>","input":{"group":"<walkers>"}},200,{}]
        ["rpc",{"method":"org.atgrp.internal.getGroup","group":"<walkers>","input":{"group":"<walkers>"}},200,{"group":{"did":"<walkers>","handle":"walkers.groups.test","viewer":{"member":false,"grantable":[]}}}]
        ["read",{"space":"at:space/<walkers>/org.atgrp.members/self","collections":["org.atgrp.membership"]},403,["Not authorized to read this space","NotAuthorized"]]
        ["rpc",{"method":"org.atgrp.requestJoin","group":"<swimmers>","input":{"group":"<swimmers>","message":"Hello"}},200,{"status":"admitted","membership":{"uri":"at:space/<swimmers>/org.atgrp.members/self/<swimmers>/org.atgrp.membership/<me>","cid":"CID"}}]
        ["rpc",{"method":"org.atgrp.requestJoin","group":"<closed>","input":{"group":"<closed>"}},400,["The group is invite-only.","JoinClosed"]]
        ["rpc",{"method":"org.atgrp.internal.getJoinRequest","group":"<track>","input":{"group":"<track>"}},404,["No request","JoinRequestNotFound"]]
        ["rpc",{"method":"org.atgrp.requestJoin","group":"<track>","input":{"group":"<track>","message":"Once."}},200,{"status":"pending","request":{"member":"<me>","message":"Once.","createdAt":"2026-10-18T19:20:00.000Z"}}]
        ["rpc",{"method":"org.atgrp.requestJoin","group":"<track>","input":{"group":"<track>","message":"Can I come?"}},200,{"status":"pending","request":{"member":"<me>","message":"Can I come?","createdAt":"2026-10-18T19:20:00.000Z"}}]
        ["rpc",{"method":"org.atgrp.internal.getJoinRequest","group":"<track>","input":{"group":"<track>"}},200,{"request":{"member":"<me>","message":"Can I come?","createdAt":"2026-10-18T19:20:00.000Z"}}]
        ["rpc",{"method":"org.atgrp.cancelJoinRequest","group":"<track>","input":{"group":"<track>"}},200,{}]
        ["rpc",{"method":"org.atgrp.cancelJoinRequest","group":"<track>","input":{"group":"<track>"}},400,["No request","JoinRequestNotFound"]]
        ["rpc",{"method":"org.atgrp.internal.getJoinRequest","group":"<track>","input":{"group":"<track>"}},404,["No request","JoinRequestNotFound"]]
        ["rpc",{"method":"org.atgrp.requestJoin","group":"<track>","input":{"group":"<track>"}},200,{"status":"pending","request":{"member":"<me>","createdAt":"2026-10-18T19:20:00.000Z"}}]
        ["rpc",{"method":"org.atgrp.internal.declineInvite","group":"<longrun>","input":{"group":"<longrun>"}},404,["No invite","InviteNotFound"]]
        ["rpc",{"method":"org.atgrp.internal.createGroup","input":{"handle":"longrun.groups.test","displayName":"Another"}},400,["Handle taken","HandleTaken"]]
        ["rpc",{"method":"org.atgrp.internal.createGroup","input":{"handle":"canal-club.groups.test","displayName":"Canal Club","description":"Tow paths.","joinPolicy":"open"}},200,{"did":"<made1>","meta":"at:space/<made1>/org.atgrp.meta/self","members":"at:space/<made1>/org.atgrp.members/self"}]
        ["resolve",{"group":"canal-club.groups.test"},200,{"did":"<made1>","handle":"canal-club.groups.test","host":"https://groups.test","hostDid":"did:web:groups.test"}]
        ["rpc",{"method":"org.atgrp.internal.getGroup","group":"<made1>","input":{"group":"<made1>"}},200,{"group":{"did":"<made1>","handle":"canal-club.groups.test","viewer":{"member":true,"grantable":[{"scope":"include:org.atgrp.authManageAdmin"},{"scope":"include:org.atgrp.authManageBasic"},{"scope":"include:org.atgrp.authManageMembers"},{"scope":"include:org.atgrp.authModerate"},{"scope":"space:org.atgrp.members?skey=self&collection=org.atgrp.membership&action=create"},{"scope":"space:org.atgrp.inbox?authority=*&skey=self&collection=org.atgrp.invite&action=read_self&action=create&action=update&action=delete"},{"scope":"space:*?manage=create&manage=delete"},{"scope":"space:*?manage=update"}]}}}]
        ["read",{"space":"at:space/<made1>/org.atgrp.meta/self","collections":["org.atgrp.about","org.atgrp.config"]},200,{"records":[["<made1>","org.atgrp.about","self",{"$type":"org.atgrp.about","displayName":"Canal Club","description":"Tow paths."}],["<made1>","org.atgrp.config","self",{"$type":"org.atgrp.config","joinPolicy":"open"}]],"members":["<made1>"]}]
        ["read",{"space":"at:space/<made1>/org.atgrp.members/self","collections":["org.atgrp.role","org.atgrp.membership"]},200,{"records":[["<made1>","org.atgrp.membership","<me>",{"$type":"org.atgrp.membership","roles":["member","admin"],"createdAt":"2026-10-18T19:20:00.000Z"}],["<made1>","org.atgrp.role","admin",{"$type":"org.atgrp.role","permissions":["include:org.atgrp.authManageAdmin","space:*?manage=create&manage=delete"],"canAssign":["*"]}],["<made1>","org.atgrp.role","member",{"$type":"org.atgrp.role","default":true,"permissions":[]}]],"members":["<made1>"]}]
        ["act",{"group":"<made1>","method":"com.atproto.server.getSession"},401,["Sign in as the group to do this","GROUP_SESSION_MISSING"]]
        ["login",{"group":"<made1>"},200,{"group":"<made1>"}]
        ["act",{"group":"<made1>","method":"com.atproto.server.getSession"},200,{"did":"<made1>","handle":"canal-club.groups.test","active":true}]
        ["rpc",{"method":"org.atgrp.internal.createGroup","input":{"handle":"quiet.groups.test","displayName":"Quiet"}},200,{"did":"<made2>","meta":"at:space/<made2>/org.atgrp.meta/self","members":"at:space/<made2>/org.atgrp.members/self"}]
        ["read",{"space":"at:space/<made2>/org.atgrp.meta/self","collections":["org.atgrp.about","org.atgrp.config"]},200,{"records":[["<made2>","org.atgrp.about","self",{"$type":"org.atgrp.about","displayName":"Quiet"}],["<made2>","org.atgrp.config","self",{"$type":"org.atgrp.config","joinPolicy":"approval"}]],"members":["<made2>"]}]
        ["rpc",{"method":"org.atgrp.internal.deleteGroup","group":"<longrun>","input":{"group":"<longrun>"}},200,{"tombstoned":true}]
        ["resolve",{"group":"<longrun>"},404,["That group could not be found","GroupNotFound"]]
        ["rpc",{"method":"org.atgrp.internal.getGroup","group":"<longrun>","input":{"group":"<longrun>"}},404,["That group could not be found","GroupNotFound"]]
        ["rpc",{"method":"org.atgrp.internal.listInvites","group":"<longrun>","input":{"group":"<longrun>"}},404,["That group could not be found","GroupNotFound"]]
        ["rpc",{"method":"org.atgrp.unknown","group":"<walkers>","input":{"group":"<walkers>"}},400,["Not a group method the app calls for you: org.atgrp.unknown","InvalidRequest"]]
        ["rpc",{"method":"org.atgrp.internal.getGroup","group":"nobody.groups.test","input":{"group":"nobody.groups.test"}},404,["That group could not be found","GroupNotFound"]]
        """#

    /// Turning Riverside Walkers' invite down.
    static let anInvite = #"""
        ["rpc",{"method":"org.atgrp.internal.declineInvite","group":"<walkers>","input":{"group":"<walkers>"}},200,{}]
        ["rpc",{"method":"org.atgrp.internal.declineInvite","group":"<walkers>","input":{"group":"<walkers>"}},404,["No invite","InviteNotFound"]]
        ["rpc",{"method":"org.atgrp.internal.getActorInvites","input":{}},200,{"invites":[]}]
        """#

    /// Everything in the groups' spaces, and who waits, at three moments: the
    /// route, what it asked for, the status, how many rows, and the first of the
    /// hash of the whole answer.
    static let wholes: [(now: String, answers: String)] = [
        ("2026-10-18T19:20:00.000Z", #"""
            ["read","at:space/<longrun>/org.atgrp.meta/self",200,2,"d76fe97a2c95ba05"]
            ["read","at:space/<longrun>/org.atgrp.members/self",200,13,"fe2a3c50dd0f1bba"]
            ["read","at:space/<walkers>/org.atgrp.meta/self",200,2,"4a88f0eb5090dc9b"]
            ["read","at:space/<walkers>/org.atgrp.members/self",403,null,"f4a4b37aec2330fb"]
            ["read","at:space/<swimmers>/org.atgrp.meta/self",200,2,"4e1d4ab6fecfdacd"]
            ["read","at:space/<swimmers>/org.atgrp.members/self",403,null,"f4a4b37aec2330fb"]
            ["read","at:space/<closed>/org.atgrp.meta/self",403,null,"f4a4b37aec2330fb"]
            ["read","at:space/<closed>/org.atgrp.members/self",403,null,"f4a4b37aec2330fb"]
            ["read","at:space/<track>/org.atgrp.meta/self",200,2,"89377154ad9a949b"]
            ["read","at:space/<track>/org.atgrp.members/self",403,null,"f4a4b37aec2330fb"]
            ["read","at:space/<longrun>/app.ethogram.group/3mtiro3e222k2",200,14,"082f59d4e5c6b27c"]
            ["read","at:space/<me>/org.atgrp.inbox/self",200,1,"76cc157f346341fd"]
            ["rpc","org.atgrp.internal.getActorInvites",200,null,"e0db1de570fead98"]
            ["rpc","org.atgrp.internal.listInvites",200,null,"1dcf1fe7397fddad"]
            ["act","org.atgrp.listJoinRequests",200,null,"810402fd7688c2ca"]
            """#),
        ("2026-12-28T09:05:00.000Z", #"""
            ["read","at:space/<longrun>/org.atgrp.meta/self",200,2,"d76fe97a2c95ba05"]
            ["read","at:space/<longrun>/org.atgrp.members/self",200,13,"ecd597ad9aafb321"]
            ["read","at:space/<walkers>/org.atgrp.meta/self",200,2,"4a88f0eb5090dc9b"]
            ["read","at:space/<walkers>/org.atgrp.members/self",403,null,"f4a4b37aec2330fb"]
            ["read","at:space/<swimmers>/org.atgrp.meta/self",200,2,"4e1d4ab6fecfdacd"]
            ["read","at:space/<swimmers>/org.atgrp.members/self",403,null,"f4a4b37aec2330fb"]
            ["read","at:space/<closed>/org.atgrp.meta/self",403,null,"f4a4b37aec2330fb"]
            ["read","at:space/<closed>/org.atgrp.members/self",403,null,"f4a4b37aec2330fb"]
            ["read","at:space/<track>/org.atgrp.meta/self",200,2,"89377154ad9a949b"]
            ["read","at:space/<track>/org.atgrp.members/self",403,null,"f4a4b37aec2330fb"]
            ["read","at:space/<longrun>/app.ethogram.group/3mz3g4qcl22k2",200,14,"b22d881bddf4f13a"]
            ["read","at:space/<me>/org.atgrp.inbox/self",200,1,"ca49260ec041c108"]
            ["rpc","org.atgrp.internal.getActorInvites",200,null,"906ba6b4c4501438"]
            ["rpc","org.atgrp.internal.listInvites",200,null,"d09751ad73c55811"]
            ["act","org.atgrp.listJoinRequests",200,null,"c09be0b23d76fa1d"]
            """#),
        ("2026-07-03T21:10:00.000Z", #"""
            ["read","at:space/<longrun>/org.atgrp.meta/self",200,2,"d76fe97a2c95ba05"]
            ["read","at:space/<longrun>/org.atgrp.members/self",200,13,"23dd75f92377ce73"]
            ["read","at:space/<walkers>/org.atgrp.meta/self",200,2,"4a88f0eb5090dc9b"]
            ["read","at:space/<walkers>/org.atgrp.members/self",403,null,"f4a4b37aec2330fb"]
            ["read","at:space/<swimmers>/org.atgrp.meta/self",200,2,"4e1d4ab6fecfdacd"]
            ["read","at:space/<swimmers>/org.atgrp.members/self",403,null,"f4a4b37aec2330fb"]
            ["read","at:space/<closed>/org.atgrp.meta/self",403,null,"f4a4b37aec2330fb"]
            ["read","at:space/<closed>/org.atgrp.members/self",403,null,"f4a4b37aec2330fb"]
            ["read","at:space/<track>/org.atgrp.meta/self",200,2,"89377154ad9a949b"]
            ["read","at:space/<track>/org.atgrp.members/self",403,null,"f4a4b37aec2330fb"]
            ["read","at:space/<longrun>/app.ethogram.group/3ml3prkzs22k2",200,14,"65d1b9377e3642ef"]
            ["read","at:space/<me>/org.atgrp.inbox/self",200,1,"880a7079e3d769e7"]
            ["rpc","org.atgrp.internal.getActorInvites",200,null,"ed8652811db3b652"]
            ["rpc","org.atgrp.internal.listInvites",200,null,"590e480acca1bc32"]
            ["act","org.atgrp.listJoinRequests",200,null,"8523c87150ea21e4"]
            """#),
    ]
}

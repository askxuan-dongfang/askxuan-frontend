#!/usr/bin/env python3
"""Local, synthetic native chat + master workspace. Never forwards calls or persists uploads."""
from datetime import date
from http.server import ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse, parse_qs
import json
import runpy

base = runpy.run_path(str(Path(__file__).resolve().parents[2] / "ios-customer/scripts/native-parity-fixture.py"))
page, data = base["page"], base["DATA"]
today = date.today().isoformat()
peer = dict(conversationId="LOCAL-CHAT", peerName="咨询会话", peerId="1", peerOpenIMId="", peerAvatar="",
            sourceType="booking", sourceId="1", bookingId="1", serviceName="预约服务", templeName="",
            bookingDate=today, expiresAt="", canChat=True, unreadCount=0, readThrough=0,
            peerReadThrough=2, lastMessageAt=today+" 10:23:00",lastMessage="收到，谢谢。")
def message(i, role, content, minute, client=""):
    return dict(id=i, clientMessageId=client or str(i), senderType=role, content=content,
                createTime=today+" 10:"+str(minute)+":00", kind="text", read=i<3)
messages=[message(1,"customer","您好，请问预约后在哪里查看服务进度？",18),
          message(2,"master","打开我的预约，点进对应订单就能查看每个阶段的记录。",21),
          message(3,"customer","收到，谢谢。",23)]
booking=dict(id="1",userId="1",templeId="local",templeName="云山寺",masterId="1",masterName="",
             serviceId="S001",serviceName="祈福",bookingDate=today,timeSlot="09:00–12:00",serviceFee=200,
             meritMoney=0,totalFee=200,paymentStatus="success",meritMoneyTier="",status="pending",note="",createdAt=today)
reviews = [dict(id=i, reviewNo=f"R-2026-{i:03d}", userId="", targetType="booking", targetId=str(i),
                rating=stars, content=text, images="[]", status="normal", createTime=today+" 12:58:00", masterReply=reply)
           for i, (stars, text, reply) in enumerate([
               (5, "预约很顺利，感谢师傅耐心讲解。", ""),
               (4, "准时收到消息，服务安排很清楚。", "感谢您的反馈。"),
               (5, "谢谢师傅。", "")], 1)]
blessings = [dict(id=i, taskNo=f"KG-2026-{i:03d}", diyOrderNo=f"DIY-{i:03d}", templeCode="LOCAL", masterCode="1",
                  status=status, certificateUrls=[], assignTime=today+" 08:30:00", completeTime="", createTime=today)
             for i, status in enumerate(["assigned", "accepted", "in_progress"], 1)]
post = dict(id="POST-1", masterId="1", type="article", title="山间日记", content="测试草稿",
            coverMediaId=7, beliefCode="folk", status="draft", auditRemark="", likeCount=0, commentCount=0,
            assets=[dict(id=i, mediaId=i, assetType="image", sort=sort) for i,sort in [(8,1),(7,0)]], createTime=today)
media = dict(id=7, mediaNo="MEDIA-7", mediaType="image", status="ready", auditStatus="approved",
             playbackUrl="", coverUrl="", coverMediaId=0, duration=0, fileSize=12, errorMessage="")
data.update({
    "live/capabilities":dict(enabled=True,provider="local",configured=True,canStart=True),
    "admin/masters/community/posts":page([post]), "media/7":media,
    "admin/messages/master":page([]),
    "admin/masters/earnings/details":page([dict(id=1,date=today,serviceType="booking",userName="示例",amount=88.5,settleStatus="pending")]),
    "chats":page([peer]),"chats/LOCAL-CHAT":peer,
    "chats/LOCAL-CHAT/call-capabilities":{"enabled":False,"iceServers":[]},
    "chats/incoming-call":{"call":None},"chats/unread":{"count":0},
    "admin/masters/schedules":page([dict(id=1,revision=3,masterCode="1",date=today,timeSlots=["09:00-12:00"],status="available",createTime=today)]),
    "admin/masters/bookings":page([booking]),"admin/masters/bookings/1":booking,
    "admin/masters/blessing-tasks": page(blessings), "admin/masters/reviews": page(reviews),
    **{f"admin/masters/blessing-tasks/{row['id']}": row for row in blessings},
    "reviews/ratings": [{"code": "1", "kind": "master", "average": 4.67, "count": 3}],
    "admin/masters/earnings/summary":{"monthIncome":0,"totalIncome":0,"withdrawable":0,"trend":[]},
    "admin/masters/service-tags":{"list":[{"serviceCode":"S001","price":88.50,"status":"enabled"}]},
    "finance/records/master":{"summary":{"pendingCents":0,"confirmedCents":0,"recordedPaidCents":0},
                              "settlements":[],"withdrawals":[],"total":0,"withdrawalTotal":0,"page":1,"pageSize":20,
                              "withdrawEnabled":False,"recordMode":"accounting_only"},
    "announcements/list":page([dict(id=1,title="服务公告",content="可在预约详情查看服务安排。",publishTime=today)]),
})
data["admin/masters/profile"]["pricing"]="功德金档位：¥99 / ¥1999\n说明：具体收费见服务与价格。"

class ChatFixture(base["Handler"]):
    def do_GET(self):
        url=urlparse(self.path)
        params = parse_qs(url.query)
        if url.path == "/api/v1/admin/masters/bookings":
            matched = all(not params.get(k) or params[k][0] == booking[field] for k,field in (("status","status"),("date","bookingDate")))
            return self.respond(page([booking] if matched else []))
        if url.path == "/api/v1/admin/masters/reviews":
            return self.respond(page([r for r in reviews if 'rating' not in params or str(r["rating"]) == params["rating"][0]]))
        if url.path == "/api/v1/admin/masters/blessing-tasks":
            return self.respond(page([b for b in blessings if 'status' not in params or b['status'] == params['status'][0]]))
        if url.path=="/api/v1/chats/LOCAL-CHAT/messages":
            after=int(parse_qs(url.query).get("afterId",[0])[0])
            return self.respond(dict(list=[m for m in messages if m["id"]>after],hasMore=False,readThrough=len(messages),peerReadThrough=2))
        return super().do_GET()
    def do_POST(self):
        path=urlparse(self.path).path
        if path == "/api/v1/admin/reviews/1/reply":
            body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))))
            if body.get("replierType") == "master" and body.get("replierId") == "" and 0 < len(body.get("content", "")) <= 500:
                return self.respond({"id": 1})
            return self.respond({}, 400)
        if path.startswith("/api/v1/chats/LOCAL-CHAT/"):
            body=self.rfile.read(int(self.headers.get("Content-Length","0")))
            if path.endswith("/read"):
                return self.respond({"readThrough":json.loads(body)["throughId"]})
            if path.endswith("/attachments"):
                assert b'form-data; name="file"' in body
                return self.respond(dict(id="file-1",name="demo.txt",contentType="text/plain",size=6,duration=0))
            if path.endswith("/messages"):
                obj=json.loads(body)
                for previous in messages:
                    if previous["clientMessageId"]==obj["clientMessageId"]:
                        return self.respond(previous)
                row=message(len(messages)+1,"customer",obj["content"],25,obj["clientMessageId"])
                messages.append(row)
                return self.respond(row)
        return super().do_POST()

if __name__=="__main__":
    print("Local native fixture listening on 127.0.0.1:18417",flush=True)
    ThreadingHTTPServer(("127.0.0.1",18417),ChatFixture).serve_forever()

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
data.update({
    "chats":page([peer]),"chats/LOCAL-CHAT":peer,
    "chats/LOCAL-CHAT/call-capabilities":{"enabled":False,"iceServers":[]},
    "chats/incoming-call":{"call":None},"chats/unread":{"count":0},
    "admin/masters/bookings":page([booking]),"admin/masters/bookings/1":booking,
    "admin/masters/blessing-tasks":page([]),"admin/masters/reviews":page([]),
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
        if url.path=="/api/v1/chats/LOCAL-CHAT/messages":
            after=int(parse_qs(url.query).get("afterId",[0])[0])
            return self.respond(dict(list=[m for m in messages if m["id"]>after],hasMore=False,readThrough=len(messages),peerReadThrough=2))
        return super().do_GET()
    def do_POST(self):
        path=urlparse(self.path).path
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

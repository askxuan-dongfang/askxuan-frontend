// Synthetic shapes for personal navigation and empty states. No accounts or business writes.
export function personalFixture(path) {
  if (path.endsWith('/products/1')) return {id:1,name:'示例商品',status:'on_shelf',price:100,stock:1,skus:[],images:[]}
  if (path.endsWith('/orders/1')) return {id:1,orderNo:'SAMPLE-1',status:'completed',totalAmount:100,payAmount:100,items:[],designId:1}
  if (path.endsWith('/diy/designs/1')) return {
    id:1,userId:2,name:'示例手串',authorName:'示例用户',totalPrice:90,status:'public',
    designData:JSON.stringify([{subtype:'main_bead',materialId:1,materialName:'木珠',spec:'8mm',quantity:18,unitPrice:5}])
  }
  if (path === '/yunxiu/api') return { user: { id: '1' } }
  if (/\/(ai\/(reports|notes|charts)|points\/(ledger|orders|products)|reviews\/ratings|orders\/1\/returns)$/.test(path)) return []
  if (path.endsWith('/ai/topics')) return [{code:'bazi',title:'示例专题',subtitle:'',priceCents:0,version:'1',chapters:[],inputSchema:{fields:[]}}]
  if (path.endsWith('/ai/reports/1')) return {id:1,skillCode:'bazi',status:'ready',title:'示例报告',chapters:[],content:'示例',summary:'示例摘要',question:'示例',unlocked:true}
  if (path.endsWith('/ai/notes/1')) return {id:1,createdAt:'2026-12-27T06:00:00Z',data:{input:{skill:'naming',naming:{purpose:'name',style:'nature',surname:'林',avoid:''}}, result:{skill:'naming',candidates:[],nextSteps:[]},favorites:[],note:''}}
  if (path.endsWith('/bookings/1/fulfillment')) return {status:'confirmed',receipts:[],logs:[],records:[]}
  if (path.endsWith('/earnings/summary')) return {monthIncome:0,totalIncome:0,withdrawable:0,trend:[]}
  if (path.endsWith('/blessing-tasks/1')) return {id:1,taskNo:'SAMPLE',diyOrderNo:'SAMPLE',status:'assigned',certificateUrls:[],assignTime:'2026-12-27T06:00:00Z'}
  if (path.endsWith('/marketing/rewards/campaigns/1')) return {campaign:{id:1,title:'示例活动',kind:'pool',status:'draft',prizes:[],rules:'',description:'',phase:'draft'},mine:null,winners:[],pointsBalance:0}
  if (path.endsWith('/points')) return { balance:0 }
  if (path.endsWith('/admin/masters/profile')) return { id:'1',dharmaName:'示例师傅',authStatus:'approved',manageBy:'temple',specialties:[] }
  if (path.endsWith('/bookings/1')) return { id:'1',userId:'1',masterId:'1',templeId:'1',serviceName:'示例服务',bookingDate:'2026-12-27',status:'confirmed',timeSlot:'10:00' }
  if (path.endsWith('/diy/creator-wallet')) return {
    account:{availableCents:0,heldCents:0,paidCents:0},pendingCents:0,rewards:[],withdrawals:[],total:0,withdrawalTotal:0,
    policy:{enabled:false,kind:'cash',rateBps:0,capCents:0,waitDays:0,minWithdrawCents:0}
  }
  if (path.endsWith('/payments/records')) return {summary:{paidCents:0,refundedCents:0,refundingCents:0},list:[],total:0,page:1,pageSize:20}
  if (path.endsWith('/finance/records/master')) return { summary:{pendingCents:0,confirmedCents:0,recordedPaidCents:0},settlements:[],withdrawals:[],total:0,withdrawalTotal:0,withdrawEnabled:false }
  if (path.endsWith('/bookings/journeys')) return { list:[],total:0,counts:{pending:0,confirmed:0,executing:0,revision:0} }
}

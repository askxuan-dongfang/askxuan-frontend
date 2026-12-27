// Read-only, synthetic records used only by the local deep-link checks.
const createTime = '2026-12-27T06:00:00Z'
const identity = {email: '', emailVerified: false, credentialState: 'unavailable', canResetPassword: false}
const temple = {
  id: 'TEST', name: '示例寺院', status: 'enabled', beliefCode: 'han_buddhism',
  serviceCodes: [], serviceTags: [], traditionCodes: [], rating: 0,
}
const master = {
  id: '1', dharmaName: '示例法师', templeId: temple.id, templeName: temple.name,
  status: 'enabled', beliefCode: temple.beliefCode, specialties: [], traditionCodes: [], rating: 0,
}
const service = {
  id: 1, templeCode: temple.id, masterCode: master.id, serviceCode: 'S006', serviceName: '示例服务',
  price: 100, status: 'off_shelf', timeSlots: [], slots: [], intentTags: [], createTime,
}
const order = {id: 1, orderNo: 'DEMO-1', userId: '1', addressId: 1, createTime}
const task = {
  id: 1, taskNo: 'TASK-1', diyOrderNo: order.orderNo, templeCode: temple.id,
  masterCode: master.id, status: 'assigned', certificateUrls: [], assignTime: createTime,
}

export function managementDetail(path) {
  switch (path) {
    case '/api/v1/admin/auth/accounts/1':
      return {
        account: {id: 1, account: 'example', name: '示例账号', roleId: 5, authzScope: 'platform', status: 'enabled', createTime},
        identity, bindings: [], loginAllowed: false, blockedReasons: [],
      }
    case '/api/v1/admin/users/1':
      return {
        user: {userId: 1, nickname: '示例用户'}, identity, status: 'enabled', preferenceTags: [],
        totalOrders: 0, totalSpent: 0, statsUpdatedAt: createTime,
      }
    case '/api/v1/admin/users/analytics/user/1':
      return []
    case '/api/v1/admin/platform/temples/1':
      return {temple, images: [], services: []}
    case '/api/v1/admin/temples/masters/1':
    case '/api/v1/admin/platform/masters/1':
      return master
    case '/api/v1/admin/temples/services/1':
    case '/api/v1/admin/diy/blessing-services/1':
      return service
    case '/api/v1/admin/temples/blessing-tasks/1':
      return task
    case '/api/v1/admin/bookings/1':
      return {
        id: '1', userId: '1', templeId: temple.id, templeName: temple.name, masterId: master.id, masterName: master.dharmaName,
        serviceId: '1', serviceName: service.serviceName, bookingDate: '2026-12-28', timeSlot: '09:00',
        serviceFee: 100, meritMoney: 0, totalFee: 100, status: 'pending', paymentStatus: 'pending', createdAt: createTime,
      }
    case '/api/v1/bookings/1/fulfillment':
      return {status: 'pending', receipts: [], logs: [], records: []}
    case '/api/v1/admin/products/1':
      return {id: 1, name: '示例商品', categoryId: 1, price: 100, stock: 1, tags: '', images: [], skus: []}
    case '/api/v1/admin/diy/materials/1':
      return {
        id: 1, name: '示例木珠', category: 'main_bead', spec: '8mm', diameterMm: 8,
        materialType: 'wood', shape: 'round', unitPrice: 100, unit: '颗', colorHex: '#8A6E4A', stock: 1,
      }
    case '/api/v1/admin/orders/1':
      return {
        ...order, totalAmount: 100, payAmount: 100, status: 'pending_payment',
        items: [{productId: 1, productName: '示例商品', price: 100, quantity: 1}],
      }
    case '/api/v1/admin/orders/returns/1':
      return {id: 1, orderId: 1, returnNo: 'RETURN-1', type: 'return', status: 'pending_review', refundAmount: 100, createTime}
    case '/api/v1/admin/diy/orders/1':
      return {
        ...order, designId: 1, materialFee: 100, blessFee: 0, totalFee: 100, status: 'pending_review', paymentStatus: 'pending',
        items: [{id: 1, materialId: 1, materialName: '示例木珠', spec: '8mm', unitPrice: 100, quantity: 1}],
      }
  }
}

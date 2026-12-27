(() => {
  if (location.origin !== 'http://127.0.0.1:18766') return
  const area = location.pathname.split('/')[1]
  if (sessionStorage.getItem('demo-session')) return
  sessionStorage.setItem('demo-session', '1')
  if (area === 'admin' || area === 'temple') {
    const key = area === 'admin' ? 'platform' : 'temple'
    const role = area === 'admin' ? 'platform_super' : 'temple_admin'
    const claims = {userId:9901, roles:[role], clientId:key+'-admin',exp:4000000000}
    localStorage.setItem('df_'+key+'_admin_token','e30.'+btoa(JSON.stringify(claims))+'.fixture')
    localStorage.setItem('df_'+key+'_admin_user',JSON.stringify({userId:9901,nickname:'示例管理员'}))
  } else if (area === 'c' || area === 'm') {
    const role = area === 'c' ? 'customer' : 'master'
    const state = {role, displayName:'示例用户', userId:1, masterId: area === 'm' ? 1 : undefined, token:'fixture'}
    localStorage.setItem('h5-auth',JSON.stringify({state,version:0}))
    localStorage.setItem('h5_token','fixture')
  }
})()

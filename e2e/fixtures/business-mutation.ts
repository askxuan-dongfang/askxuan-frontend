export function isBusinessMutation(method: string, path: string): boolean {
  return method !== 'GET' && !(method === 'POST' && path === '/api/v1/users/analytics/events');
}

import { onBeforeUnmount, onMounted, ref } from 'vue'

export function usePhoneViewport() {
  const query = window.matchMedia('(max-width: 767px)')
  const phone = ref(query.matches)
  const update = (event: MediaQueryListEvent) => { phone.value = event.matches }
  onMounted(() => query.addEventListener('change', update))
  onBeforeUnmount(() => query.removeEventListener('change', update))
  return phone
}

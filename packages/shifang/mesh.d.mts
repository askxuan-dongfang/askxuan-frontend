export function decodeMesh<T extends { BufferGeometry: new () => any }>(
  three: T,
  decoder: unknown,
  item: { key: string; id: number; sculpted: boolean },
  buffer: ArrayBuffer,
): Promise<InstanceType<T['BufferGeometry']>>
export function bronzeSTL<T extends { BufferGeometry: new () => any }>(
  three: T,
  buffer: ArrayBuffer,
): InstanceType<T['BufferGeometry']>

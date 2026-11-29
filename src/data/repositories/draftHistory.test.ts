import { SupabaseScheduleRepository } from "./SupabaseScheduleRepository"
import { supabase } from "@/shared/api/supabase"

jest.mock("@/shared/api/supabase", () => ({ supabase: { from: jest.fn(), rpc: jest.fn() } }))
jest.mock("@/shared/api/LiturgyService", () => ({ LiturgyService: { getLiturgyColorForDate: jest.fn().mockResolvedValue(null) } }))

const builder = (data: any) => {
  const b: any = {}
  for (const m of ["select", "eq", "gte", "lte", "order", "in"]) b[m] = jest.fn().mockReturnValue(b)
  b.then = (resolve: any) => resolve({ data, error: null })
  return b
}

const setup = (isPublished: boolean) => {
  const masses = [{ id: "m1", date: "2099-12-01", time: "10:00", is_published: isPublished, liturgical_color: "green",
    slots: [{ id: "s1", role: "2L", profile_id: "p2", original_profile_id: null }] }]
  const history = [{ slot_id: "s1", occurred_at: "2026-11-29", profile: { full_name: "Iza", archived_at: null } }]
  ;(supabase.from as jest.Mock).mockImplementation((t: string) =>
    builder(t === "masses" ? masses : t === "schedule_assignment_history" ? history : [{ id: "p2", full_name: "Leitor Teste" }]))
}

describe("histórico 'Anteriormente' só vale para escala publicada", () => {
  beforeEach(() => jest.clearAllMocks())

  it("não expõe trocas feitas em rascunho", async () => {
    setup(false)
    const [mass] = await new SupabaseScheduleRepository().listForMonth(new Date("2099-12-15"), true)
    expect(mass.slots[0].previousAssignments).toEqual([])
  })

  it("mantém o histórico em escala publicada", async () => {
    setup(true)
    const [mass] = await new SupabaseScheduleRepository().listForMonth(new Date("2099-12-15"), true)
    expect(mass.slots[0].previousAssignments).toHaveLength(1)
  })
})

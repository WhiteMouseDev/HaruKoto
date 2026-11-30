// @vitest-environment node
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { POST as claimMission } from '@/app/api/v1/missions/claim/route';
import { GET as getTodayMissions } from '@/app/api/v1/missions/today/route';

const mocks = vi.hoisted(() => ({
  getUser: vi.fn(),
  achievements: vi.fn(),
  prisma: {
    dailyMission: { findMany: vi.fn() },
    dailyProgress: { findUnique: vi.fn() },
    $transaction: vi.fn(),
  },
  tx: {
    $queryRaw: vi.fn(),
    dailyMission: {
      findFirst: vi.fn(),
      findMany: vi.fn(),
      update: vi.fn(),
      updateMany: vi.fn(),
    },
    user: { update: vi.fn() },
  },
}));

vi.mock('@harukoto/database', () => ({ prisma: mocks.prisma }));
vi.mock('@/lib/supabase/server', () => ({
  createClient: async () => ({ auth: { getUser: mocks.getUser } }),
}));
vi.mock('@/lib/gamification', async (original) => ({
  ...(await original<typeof import('@/lib/gamification')>()),
  checkAndGrantAchievements: mocks.achievements,
}));

const userId = '10000000-0000-4000-8000-000000000001';
const missionId = '10000000-0000-4000-8000-000000000002';
const otherMissionId = '10000000-0000-4000-8000-000000000003';
const mission = {
  id: missionId,
  userId,
  missionType: 'words_5',
  targetCount: 5,
  currentCount: 5,
  isCompleted: true,
  rewardClaimed: false,
};

const claimRequest = () =>
  new Request('http://localhost/api/v1/missions/claim', {
    method: 'POST',
    body: JSON.stringify({ missionId }),
  });

beforeEach(() => {
  vi.resetAllMocks();
  mocks.getUser.mockResolvedValue({ data: { user: { id: userId } } });
  mocks.prisma.$transaction.mockImplementation(async (callback) =>
    callback(mocks.tx)
  );
  mocks.tx.$queryRaw.mockResolvedValue([
    { id: userId, experiencePoints: 140, level: 2, streakCount: 1 },
  ]);
  mocks.achievements.mockResolvedValue([]);
});

describe('mission rewards use the current locked account XP', () => {
  it('preserves XP earned before a manual claim acquires the user lock', async () => {
    mocks.tx.dailyMission.findFirst.mockResolvedValue(mission);

    const response = await claimMission(claimRequest());

    expect(response.status).toBe(200);
    expect(await response.json()).toMatchObject({ xpReward: 10, totalXp: 150 });
    expect(mocks.tx.$queryRaw).toHaveBeenCalledBefore(
      mocks.tx.dailyMission.findFirst
    );
    expect(mocks.tx.user.update).toHaveBeenCalledWith({
      where: { id: userId },
      data: { experiencePoints: 150, level: 2 },
    });
  });

  it('skips a manual claim that another request already granted', async () => {
    mocks.tx.dailyMission.findFirst.mockResolvedValue({
      ...mission,
      rewardClaimed: true,
    });

    const response = await claimMission(claimRequest());

    expect(response.status).toBe(400);
    expect(mocks.tx.dailyMission.update).not.toHaveBeenCalled();
    expect(mocks.tx.user.update).not.toHaveBeenCalled();
  });

  it('auto-claims only the newly eligible missions after locking the user', async () => {
    mocks.prisma.dailyMission.findMany.mockResolvedValue([
      mission,
      {
        ...mission,
        id: otherMissionId,
        missionType: 'quiz_1',
        currentCount: 1,
        targetCount: 1,
      },
    ]);
    mocks.prisma.dailyProgress.findUnique.mockResolvedValue(null);
    mocks.tx.dailyMission.findMany.mockResolvedValue([
      { id: missionId, rewardClaimed: true },
      { id: otherMissionId, rewardClaimed: false },
    ]);

    const response = await getTodayMissions();

    expect(response.status).toBe(200);
    expect(mocks.tx.$queryRaw).toHaveBeenCalledBefore(
      mocks.tx.dailyMission.findMany
    );
    expect(mocks.tx.dailyMission.updateMany).toHaveBeenCalledWith({
      where: { id: { in: [otherMissionId] } },
      data: { rewardClaimed: true },
    });
    expect(mocks.tx.user.update).toHaveBeenCalledWith({
      where: { id: userId },
      data: { experiencePoints: 150, level: 2 },
    });
    const payload = await response.json();
    expect(
      payload.missions.map(
        (entry: { rewardClaimed: boolean }) => entry.rewardClaimed
      )
    ).toEqual([true, true]);
  });
});

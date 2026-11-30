import { NextResponse } from 'next/server';
import { createClient } from '@/lib/supabase/server';
import { prisma } from '@harukoto/database';
import { z } from 'zod';
import { calculateLevel, checkAndGrantAchievements } from '@/lib/gamification';
import { lockStudyActivityUser } from '@/lib/study-activity-lock';

const claimSchema = z.object({
  missionId: z.string().uuid(),
});

const XP_REWARDS: Record<string, number> = {
  words_5: 10,
  words_10: 20,
  quiz_1: 10,
  quiz_3: 25,
  correct_10: 15,
  correct_20: 30,
  chat_1: 15,
  chat_2: 30,
};

export async function POST(request: Request) {
  try {
    const supabase = await createClient();
    const {
      data: { user },
    } = await supabase.auth.getUser();
    if (!user) {
      return NextResponse.json({ error: '인증이 필요합니다' }, { status: 401 });
    }

    const body = await request.json();
    const parsed = claimSchema.safeParse(body);
    if (!parsed.success) {
      return NextResponse.json(
        { error: 'Invalid request', details: parsed.error.flatten().fieldErrors },
        { status: 400 }
      );
    }

    const claim = await prisma.$transaction(async (tx) => {
      const currentUser = await lockStudyActivityUser(tx, user.id);
      const mission = await tx.dailyMission.findFirst({
        where: {
          id: parsed.data.missionId,
          userId: user.id,
        },
      });

      if (!mission) {
        return { error: '미션을 찾을 수 없습니다', status: 404 };
      }
      if (!mission.isCompleted) {
        return { error: '미션이 아직 완료되지 않았습니다', status: 400 };
      }
      if (mission.rewardClaimed) {
        return { error: '이미 보상을 받았습니다', status: 400 };
      }

      const xpReward = XP_REWARDS[mission.missionType] ?? 10;
      const totalXp = currentUser.experiencePoints + xpReward;
      const { level: newLevel } = calculateLevel(totalXp);

      await tx.dailyMission.update({
        where: { id: mission.id },
        data: { rewardClaimed: true },
      });
      await tx.user.update({
        where: { id: user.id },
        data: { experiencePoints: totalXp, level: newLevel },
      });
      return {
        xpReward,
        totalXp,
        newLevel,
        oldLevel: currentUser.level,
        streakCount: currentUser.streakCount,
      };
    });

    if (claim.error !== undefined) {
      return NextResponse.json({ error: claim.error }, { status: claim.status });
    }

    // 업적 + 캐릭터 해금 체크
    const { xpReward, totalXp, newLevel, oldLevel, streakCount } = claim;
    const events = await checkAndGrantAchievements(user.id, {
      totalXp,
      newLevel,
      oldLevel,
      streakCount,
    });

    return NextResponse.json({
      success: true,
      xpReward,
      totalXp,
      events,
    });
  } catch (err) {
    console.error('Mission claim error:', err);
    return NextResponse.json(
      { error: 'Internal server error' },
      { status: 500 }
    );
  }
}

"""
Rewards & Loyalty Program Routes
- Points system
- Earn points on transactions
- Redeem points for discounts
- Referral system
- Achievements/badges
"""
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from typing import Optional, List
from datetime import datetime, timezone
import uuid

router = APIRouter(prefix="/rewards", tags=["Rewards"])

# Models
class RedeemPointsRequest(BaseModel):
    points: int
    redemption_type: str = "discount"  # discount, airtime, cash

class ReferralRequest(BaseModel):
    referred_phone: str

# Dependency injection
db = None
get_current_user = None
POINTS_PER_100_MWK = 1
POINTS_VALUE_MWK = 0.5  # Each point worth 0.5 MWK

def init_router(database, auth_dependency):
    global db, get_current_user
    db = database
    get_current_user = auth_dependency
    return router

# Achievements configuration
ACHIEVEMENTS = [
    {"id": "first_payment", "name": "First Timer", "description": "Complete your first payment", "points": 100, "icon": "🎉"},
    {"id": "five_payments", "name": "Regular User", "description": "Complete 5 payments", "points": 250, "icon": "⭐"},
    {"id": "twenty_payments", "name": "Power User", "description": "Complete 20 payments", "points": 500, "icon": "🏆"},
    {"id": "fifty_payments", "name": "Champion", "description": "Complete 50 payments", "points": 1000, "icon": "👑"},
    {"id": "hundred_payments", "name": "Legend", "description": "Complete 100 payments", "points": 2500, "icon": "🌟"},
    {"id": "first_referral", "name": "Influencer", "description": "Refer your first friend", "points": 500, "icon": "🤝"},
    {"id": "five_referrals", "name": "Ambassador", "description": "Refer 5 friends", "points": 1500, "icon": "🎖️"},
    {"id": "wallet_user", "name": "Wallet Pro", "description": "Use wallet for 10 payments", "points": 300, "icon": "💰"},
    {"id": "big_spender", "name": "Big Spender", "description": "Spend MWK 100,000 total", "points": 1000, "icon": "💎"},
    {"id": "early_bird", "name": "Early Bird", "description": "Pay bill before due date 5 times", "points": 200, "icon": "🐦"},
]

# Routes
@router.get("/summary")
async def get_rewards_summary(current_user: dict = Depends(lambda: get_current_user)):
    """Get rewards summary for user"""
    # Get wallet for points
    wallet = await db.wallets.find_one({"user_id": current_user["id"]}, {"_id": 0})
    if not wallet:
        wallet = {"points": 0, "total_earned_points": 0}
    
    # Get referral stats
    referrals = await db.referrals.count_documents({"referrer_id": current_user["id"], "completed": True})
    pending_referrals = await db.referrals.count_documents({"referrer_id": current_user["id"], "completed": False})
    
    # Get achievements
    user_achievements = await db.user_achievements.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    
    earned_achievement_ids = [a["achievement_id"] for a in user_achievements]
    
    return {
        "points": wallet.get("points", 0),
        "total_earned_points": wallet.get("total_earned_points", 0),
        "points_value_mwk": wallet.get("points", 0) * POINTS_VALUE_MWK,
        "referrals": referrals,
        "pending_referrals": pending_referrals,
        "achievements_earned": len(user_achievements),
        "achievements_total": len(ACHIEVEMENTS),
        "referral_code": current_user.get("referral_code", current_user["id"][:8].upper())
    }

@router.get("/points-history")
async def get_points_history(
    limit: int = 50,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Get points earning/redemption history"""
    history = await db.points_history.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).limit(limit).to_list(limit)
    
    return history

@router.post("/redeem")
async def redeem_points(
    request: RedeemPointsRequest,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Redeem points for rewards"""
    wallet = await db.wallets.find_one({"user_id": current_user["id"]}, {"_id": 0})
    if not wallet or wallet.get("points", 0) < request.points:
        raise HTTPException(status_code=400, detail="Insufficient points")
    
    if request.points < 100:
        raise HTTPException(status_code=400, detail="Minimum redemption is 100 points")
    
    # Calculate value
    value_mwk = request.points * POINTS_VALUE_MWK
    
    # Deduct points
    await db.wallets.update_one(
        {"user_id": current_user["id"]},
        {"$inc": {"points": -request.points}}
    )
    
    redemption_id = str(uuid.uuid4())
    
    if request.redemption_type == "discount":
        # Create discount code
        discount_code = f"RWD{redemption_id[:8].upper()}"
        await db.discount_codes.insert_one({
            "id": redemption_id,
            "user_id": current_user["id"],
            "code": discount_code,
            "value": value_mwk,
            "points_used": request.points,
            "used": False,
            "created_at": datetime.now(timezone.utc).isoformat(),
            "expires_at": (datetime.now(timezone.utc).replace(day=datetime.now().day + 30)).isoformat()
        })
        
        result = {
            "type": "discount",
            "discount_code": discount_code,
            "value": value_mwk
        }
    else:  # cash - add to wallet
        await db.wallets.update_one(
            {"user_id": current_user["id"]},
            {"$inc": {"balance": value_mwk}}
        )
        result = {
            "type": "cash",
            "amount_added": value_mwk
        }
    
    # Record redemption
    await db.points_history.insert_one({
        "id": redemption_id,
        "user_id": current_user["id"],
        "type": "redemption",
        "points": -request.points,
        "description": f"Redeemed {request.points} points for MWK {value_mwk:,.0f} {request.redemption_type}",
        "created_at": datetime.now(timezone.utc).isoformat()
    })
    
    return {
        "success": True,
        "points_used": request.points,
        "value_mwk": value_mwk,
        "remaining_points": wallet["points"] - request.points,
        **result
    }

@router.get("/referral-code")
async def get_referral_code(current_user: dict = Depends(lambda: get_current_user)):
    """Get or generate user's referral code"""
    user = await db.users.find_one({"id": current_user["id"]}, {"_id": 0})
    
    if not user.get("referral_code"):
        referral_code = f"REF{current_user['id'][:6].upper()}"
        await db.users.update_one(
            {"id": current_user["id"]},
            {"$set": {"referral_code": referral_code}}
        )
    else:
        referral_code = user["referral_code"]
    
    # Get referral stats
    total_referrals = await db.referrals.count_documents({"referrer_id": current_user["id"]})
    completed_referrals = await db.referrals.count_documents({"referrer_id": current_user["id"], "completed": True})
    total_earned = completed_referrals * 500  # 500 points per referral
    
    return {
        "referral_code": referral_code,
        "referral_link": f"https://smartpay-utility.preview.emergentagent.com/register?ref={referral_code}",
        "total_referrals": total_referrals,
        "completed_referrals": completed_referrals,
        "points_earned": total_earned,
        "reward_per_referral": 500
    }

@router.post("/apply-referral")
async def apply_referral_code(
    referral_code: str,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Apply a referral code (for new users)"""
    # Check if user already used a referral
    existing = await db.referrals.find_one({"referred_id": current_user["id"]})
    if existing:
        raise HTTPException(status_code=400, detail="You have already used a referral code")
    
    # Find referrer
    referrer = await db.users.find_one({"referral_code": referral_code.upper()}, {"_id": 0})
    if not referrer:
        raise HTTPException(status_code=404, detail="Invalid referral code")
    
    if referrer["id"] == current_user["id"]:
        raise HTTPException(status_code=400, detail="Cannot use your own referral code")
    
    # Create referral record
    await db.referrals.insert_one({
        "id": str(uuid.uuid4()),
        "referrer_id": referrer["id"],
        "referred_id": current_user["id"],
        "referral_code": referral_code.upper(),
        "completed": False,  # Becomes true after first payment
        "created_at": datetime.now(timezone.utc).isoformat()
    })
    
    # Give new user welcome bonus
    wallet = await db.wallets.find_one({"user_id": current_user["id"]})
    if wallet:
        await db.wallets.update_one(
            {"user_id": current_user["id"]},
            {"$inc": {"points": 100}}  # 100 welcome points
        )
    
    return {
        "success": True,
        "message": "Referral code applied! You earned 100 welcome points.",
        "referrer": referrer["full_name"]
    }

@router.get("/achievements")
async def get_achievements(current_user: dict = Depends(lambda: get_current_user)):
    """Get all achievements and user's progress"""
    user_achievements = await db.user_achievements.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    
    earned_ids = {a["achievement_id"]: a for a in user_achievements}
    
    result = []
    for achievement in ACHIEVEMENTS:
        earned = earned_ids.get(achievement["id"])
        result.append({
            **achievement,
            "earned": earned is not None,
            "earned_at": earned["earned_at"] if earned else None
        })
    
    return result

@router.get("/leaderboard")
async def get_leaderboard(limit: int = 20):
    """Get top users by points"""
    pipeline = [
        {"$sort": {"total_earned_points": -1}},
        {"$limit": limit},
        {"$lookup": {
            "from": "users",
            "localField": "user_id",
            "foreignField": "id",
            "as": "user"
        }},
        {"$unwind": "$user"},
        {"$project": {
            "_id": 0,
            "rank": {"$literal": 0},
            "full_name": "$user.full_name",
            "points": "$total_earned_points",
            "level": {"$floor": {"$divide": ["$total_earned_points", 1000]}}
        }}
    ]
    
    results = await db.wallets.aggregate(pipeline).to_list(limit)
    
    # Add ranks
    for i, r in enumerate(results):
        r["rank"] = i + 1
        # Mask name for privacy
        name_parts = r["full_name"].split()
        if len(name_parts) > 1:
            r["full_name"] = f"{name_parts[0]} {name_parts[-1][0]}."
    
    return results

# Helper function to award achievement
async def check_and_award_achievements(user_id: str):
    """Check and award any new achievements"""
    # Get user stats
    tx_count = await db.transactions.count_documents({"user_id": user_id, "status": "success"})
    wallet_tx_count = await db.transactions.count_documents({"user_id": user_id, "status": "success", "payment_method": "wallet"})
    referral_count = await db.referrals.count_documents({"referrer_id": user_id, "completed": True})
    
    # Calculate total spent
    pipeline = [
        {"$match": {"user_id": user_id, "status": "success"}},
        {"$group": {"_id": None, "total": {"$sum": "$amount"}}}
    ]
    total_result = await db.transactions.aggregate(pipeline).to_list(1)
    total_spent = total_result[0]["total"] if total_result else 0
    
    # Check each achievement
    achievements_to_award = []
    
    if tx_count >= 1:
        achievements_to_award.append("first_payment")
    if tx_count >= 5:
        achievements_to_award.append("five_payments")
    if tx_count >= 20:
        achievements_to_award.append("twenty_payments")
    if tx_count >= 50:
        achievements_to_award.append("fifty_payments")
    if tx_count >= 100:
        achievements_to_award.append("hundred_payments")
    if referral_count >= 1:
        achievements_to_award.append("first_referral")
    if referral_count >= 5:
        achievements_to_award.append("five_referrals")
    if wallet_tx_count >= 10:
        achievements_to_award.append("wallet_user")
    if total_spent >= 100000:
        achievements_to_award.append("big_spender")
    
    # Award new achievements
    total_points_earned = 0
    for achievement_id in achievements_to_award:
        existing = await db.user_achievements.find_one({
            "user_id": user_id,
            "achievement_id": achievement_id
        })
        
        if not existing:
            achievement = next((a for a in ACHIEVEMENTS if a["id"] == achievement_id), None)
            if achievement:
                await db.user_achievements.insert_one({
                    "id": str(uuid.uuid4()),
                    "user_id": user_id,
                    "achievement_id": achievement_id,
                    "earned_at": datetime.now(timezone.utc).isoformat()
                })
                
                # Award points
                await db.wallets.update_one(
                    {"user_id": user_id},
                    {"$inc": {"points": achievement["points"], "total_earned_points": achievement["points"]}}
                )
                
                total_points_earned += achievement["points"]
                
                # Record in history
                await db.points_history.insert_one({
                    "id": str(uuid.uuid4()),
                    "user_id": user_id,
                    "type": "achievement",
                    "points": achievement["points"],
                    "description": f"Achievement unlocked: {achievement['name']}",
                    "created_at": datetime.now(timezone.utc).isoformat()
                })
    
    return total_points_earned

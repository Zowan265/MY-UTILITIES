"""
Rewards & Loyalty Program Routes
- 2% rewards on all transactions
- Points redemption (cash to wallet or discount codes)
- Referral system
- Achievements/badges
- Leaderboard
"""
from fastapi import APIRouter, HTTPException, Depends
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from pydantic import BaseModel
from typing import Optional
from datetime import datetime, timezone, timedelta
import uuid
import os
from motor.motor_asyncio import AsyncIOMotorClient
from jose import jwt, JWTError

router = APIRouter(prefix="/rewards", tags=["Rewards"])

# Database connection
mongo_url = os.environ.get('MONGO_URL', 'mongodb://localhost:27017')
client = AsyncIOMotorClient(mongo_url)
db = client[os.environ.get('DB_NAME', 'test_database')]

# JWT Config
JWT_SECRET = os.environ.get('JWT_SECRET', 'myutilities_secret_key_2024')
JWT_ALGORITHM = "HS256"

# Rewards Configuration
POINTS_PER_100_MWK = 2  # 2% rewards = 2 points per K1
POINTS_VALUE_MWK = 0.5  # Each point worth K0.5 (redeemable)
REFERRAL_BONUS_POINTS = 500  # Points for referring a friend
WELCOME_BONUS_POINTS = 100  # Points for new users using referral

security = HTTPBearer(auto_error=False)

# Models
class RedeemPointsRequest(BaseModel):
    points: int
    redemption_type: str = "cash"  # cash (to wallet), discount

class ApplyReferralRequest(BaseModel):
    referral_code: str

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
]

# Auth dependency
async def get_current_user(credentials: HTTPAuthorizationCredentials = Depends(security)):
    if not credentials:
        raise HTTPException(status_code=401, detail="Not authenticated")
    try:
        payload = jwt.decode(credentials.credentials, JWT_SECRET, algorithms=[JWT_ALGORITHM])
        user_id = payload.get("sub")
        if not user_id:
            raise HTTPException(status_code=401, detail="Invalid token")
        user = await db.users.find_one({"id": user_id}, {"_id": 0})
        if not user:
            raise HTTPException(status_code=401, detail="User not found")
        return user
    except JWTError:
        raise HTTPException(status_code=401, detail="Invalid token")

async def get_or_create_wallet(user_id: str):
    """Get or create user wallet"""
    wallet = await db.wallets.find_one({"user_id": user_id}, {"_id": 0})
    if not wallet:
        wallet = {
            "id": str(uuid.uuid4()),
            "user_id": user_id,
            "balance": 0.0,
            "currency": "MWK",
            "points": 0,
            "total_earned_points": 0,
            "created_at": datetime.now(timezone.utc).isoformat(),
            "updated_at": datetime.now(timezone.utc).isoformat()
        }
        await db.wallets.insert_one(wallet)
        wallet.pop("_id", None)
    return wallet

# Routes
@router.get("/summary")
async def get_rewards_summary(current_user: dict = Depends(get_current_user)):
    """Get rewards summary for user"""
    wallet = await get_or_create_wallet(current_user["id"])
    
    # Get referral stats
    referrals = await db.referrals.count_documents({"referrer_id": current_user["id"], "completed": True})
    pending_referrals = await db.referrals.count_documents({"referrer_id": current_user["id"], "completed": False})
    
    # Get achievements
    user_achievements = await db.user_achievements.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    
    # Get or generate referral code
    referral_code = current_user.get("referral_code")
    if not referral_code:
        referral_code = f"REF{current_user['id'][:6].upper()}"
        await db.users.update_one(
            {"id": current_user["id"]},
            {"$set": {"referral_code": referral_code}}
        )
    
    return {
        "points": wallet.get("points", 0),
        "total_earned_points": wallet.get("total_earned_points", 0),
        "points_value_mwk": wallet.get("points", 0) * POINTS_VALUE_MWK,
        "referrals": referrals,
        "pending_referrals": pending_referrals,
        "referral_earnings": referrals * REFERRAL_BONUS_POINTS,
        "achievements_earned": len(user_achievements),
        "achievements_total": len(ACHIEVEMENTS),
        "referral_code": referral_code,
        "points_per_100_mwk": POINTS_PER_100_MWK,
        "point_value": POINTS_VALUE_MWK
    }

@router.get("/points-history")
async def get_points_history(
    limit: int = 50,
    current_user: dict = Depends(get_current_user)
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
    current_user: dict = Depends(get_current_user)
):
    """Redeem points for wallet cash or discount codes"""
    wallet = await get_or_create_wallet(current_user["id"])
    
    if wallet.get("points", 0) < request.points:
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
        expires_at = datetime.now(timezone.utc) + timedelta(days=30)
        
        await db.discount_codes.insert_one({
            "id": redemption_id,
            "user_id": current_user["id"],
            "code": discount_code,
            "value": value_mwk,
            "points_used": request.points,
            "used": False,
            "created_at": datetime.now(timezone.utc).isoformat(),
            "expires_at": expires_at.isoformat()
        })
        
        result = {
            "type": "discount",
            "discount_code": discount_code,
            "value": value_mwk,
            "expires_at": expires_at.isoformat()
        }
    else:
        # Add cash to wallet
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
async def get_referral_code(current_user: dict = Depends(get_current_user)):
    """Get or generate user's referral code"""
    referral_code = current_user.get("referral_code")
    
    if not referral_code:
        referral_code = f"REF{current_user['id'][:6].upper()}"
        await db.users.update_one(
            {"id": current_user["id"]},
            {"$set": {"referral_code": referral_code}}
        )
    
    # Get referral stats
    total_referrals = await db.referrals.count_documents({"referrer_id": current_user["id"]})
    completed_referrals = await db.referrals.count_documents({"referrer_id": current_user["id"], "completed": True})
    total_earned = completed_referrals * REFERRAL_BONUS_POINTS
    
    # Get frontend URL for referral link
    frontend_url = os.environ.get('FRONTEND_URL', 'https://smartpay-utility.preview.emergentagent.com')
    
    return {
        "referral_code": referral_code,
        "referral_link": f"{frontend_url}/register?ref={referral_code}",
        "total_referrals": total_referrals,
        "completed_referrals": completed_referrals,
        "points_earned": total_earned,
        "reward_per_referral": REFERRAL_BONUS_POINTS
    }

@router.post("/apply-referral")
async def apply_referral_code(
    request: ApplyReferralRequest,
    current_user: dict = Depends(get_current_user)
):
    """Apply a referral code (for new users)"""
    # Check if user already used a referral
    existing = await db.referrals.find_one({"referred_id": current_user["id"]})
    if existing:
        raise HTTPException(status_code=400, detail="You have already used a referral code")
    
    # Find referrer
    referrer = await db.users.find_one({"referral_code": request.referral_code.upper()}, {"_id": 0})
    if not referrer:
        raise HTTPException(status_code=404, detail="Invalid referral code")
    
    if referrer["id"] == current_user["id"]:
        raise HTTPException(status_code=400, detail="Cannot use your own referral code")
    
    # Create referral record
    await db.referrals.insert_one({
        "id": str(uuid.uuid4()),
        "referrer_id": referrer["id"],
        "referred_id": current_user["id"],
        "referral_code": request.referral_code.upper(),
        "completed": False,  # Becomes true after first payment
        "created_at": datetime.now(timezone.utc).isoformat()
    })
    
    # Give new user welcome bonus
    wallet = await get_or_create_wallet(current_user["id"])
    await db.wallets.update_one(
        {"user_id": current_user["id"]},
        {"$inc": {"points": WELCOME_BONUS_POINTS, "total_earned_points": WELCOME_BONUS_POINTS}}
    )
    
    # Record in history
    await db.points_history.insert_one({
        "id": str(uuid.uuid4()),
        "user_id": current_user["id"],
        "type": "referral_welcome",
        "points": WELCOME_BONUS_POINTS,
        "description": f"Welcome bonus for using referral code",
        "created_at": datetime.now(timezone.utc).isoformat()
    })
    
    return {
        "success": True,
        "message": f"Referral code applied! You earned {WELCOME_BONUS_POINTS} welcome points.",
        "referrer": referrer["full_name"],
        "points_earned": WELCOME_BONUS_POINTS
    }

@router.get("/achievements")
async def get_achievements(current_user: dict = Depends(get_current_user)):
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
    """Get top users by total earned points"""
    pipeline = [
        {"$sort": {"total_earned_points": -1}},
        {"$limit": limit},
        {"$lookup": {
            "from": "users",
            "localField": "user_id",
            "foreignField": "id",
            "as": "user"
        }},
        {"$unwind": {"path": "$user", "preserveNullAndEmptyArrays": True}},
        {"$project": {
            "_id": 0,
            "user_id": 1,
            "full_name": {"$ifNull": ["$user.full_name", "Anonymous"]},
            "points": "$total_earned_points",
            "level": {"$floor": {"$divide": [{"$ifNull": ["$total_earned_points", 0]}, 1000]}}
        }}
    ]
    
    results = await db.wallets.aggregate(pipeline).to_list(limit)
    
    # Add ranks and mask names for privacy
    for i, r in enumerate(results):
        r["rank"] = i + 1
        if r.get("full_name") and r["full_name"] != "Anonymous":
            name_parts = r["full_name"].split()
            if len(name_parts) > 1:
                r["full_name"] = f"{name_parts[0]} {name_parts[-1][0]}."
    
    return results

# Helper function to check and award achievements (called after transactions)
async def check_and_award_achievements(user_id: str):
    """Check and award any new achievements - called after transactions"""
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
    achievements_to_check = []
    
    if tx_count >= 1:
        achievements_to_check.append("first_payment")
    if tx_count >= 5:
        achievements_to_check.append("five_payments")
    if tx_count >= 20:
        achievements_to_check.append("twenty_payments")
    if tx_count >= 50:
        achievements_to_check.append("fifty_payments")
    if tx_count >= 100:
        achievements_to_check.append("hundred_payments")
    if referral_count >= 1:
        achievements_to_check.append("first_referral")
    if referral_count >= 5:
        achievements_to_check.append("five_referrals")
    if wallet_tx_count >= 10:
        achievements_to_check.append("wallet_user")
    if total_spent >= 100000:
        achievements_to_check.append("big_spender")
    
    # Award new achievements
    total_points_earned = 0
    for achievement_id in achievements_to_check:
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
                
                # Create notification
                await db.notifications.insert_one({
                    "id": str(uuid.uuid4()),
                    "user_id": user_id,
                    "title": "Achievement Unlocked! 🎉",
                    "message": f"You earned '{achievement['name']}' - {achievement['points']} points!",
                    "type": "achievement",
                    "data": {"achievement_id": achievement_id, "points": achievement["points"]},
                    "read": False,
                    "created_at": datetime.now(timezone.utc).isoformat()
                })
    
    return total_points_earned

# Export for initialization
def init_router(database=None, auth_dependency=None):
    """Initialize router - for compatibility with server.py"""
    return router

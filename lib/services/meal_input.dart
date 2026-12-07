import '../data/dish_db.dart';
import '../models/dish_model.dart';
import '../models/product_model.dart';
import 'api_service.dart';

/// MealInput
/// ─────────
/// Interface for meal-based ingredient & nutrition analysis without a barcode.
///
/// NOTE: Photo-based food recognition is intentionally a future step. Keeping
/// this [MealInput] interface ensures an image classifier can later produce a
/// predicted dish name and invoke [analyzeDishByName] / [analyzeMeal] through
/// the exact same analysis and personalization pipeline as packaged foods.
abstract class MealInput {
  Future<List<DishModel>> searchDishes(String query);
  Future<ProductModel> analyzeMeal(DishModel dish);
  Future<ProductModel?> analyzeDishByName(String dishName);
}

/// DishNameMealInput
/// ─────────────────
/// Text/selection implementation of [MealInput] backed by [DishDB]
/// (`assets/data/dishes.json`).
///
/// Future step: replace or wrap this with a visual dish-classifier implementation
/// that maps a meal photo -> predicted dish name -> `findBestMatch` -> `analyzeMeal`.
class DishNameMealInput implements MealInput {
  final DishDB _dishDb;

  DishNameMealInput({DishDB? dishDb}) : _dishDb = dishDb ?? DishDB();

  @override
  Future<List<DishModel>> searchDishes(String query) async {
    await _dishDb.init();
    return _dishDb.search(query);
  }

  @override
  Future<ProductModel> analyzeMeal(DishModel dish) {
    return ApiService.analyzeMeal(dish);
  }

  @override
  Future<ProductModel?> analyzeDishByName(String dishName) async {
    await _dishDb.init();
    final match = _dishDb.findBestMatch(dishName);
    if (match == null) return null;
    return analyzeMeal(match);
  }
}

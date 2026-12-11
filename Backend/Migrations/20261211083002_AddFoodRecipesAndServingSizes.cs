using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace FitLife.Backend.Migrations
{
    /// <inheritdoc />
    public partial class AddFoodRecipesAndServingSizes : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "ServingKind",
                table: "NutritionProduct",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "ServingsJson",
                table: "NutritionProduct",
                type: "text",
                nullable: true);

            migrationBuilder.CreateTable(
                name: "NutritionRecipe",
                columns: table => new
                {
                    OwnerId = table.Column<string>(type: "character varying(36)", maxLength: 36, nullable: false),
                    Kind = table.Column<string>(type: "character varying(16)", maxLength: 16, nullable: false),
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    Name = table.Column<string>(type: "text", nullable: false),
                    YieldGrams = table.Column<double>(type: "double precision", nullable: false),
                    ServingCount = table.Column<int>(type: "integer", nullable: true),
                    Note = table.Column<string>(type: "text", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_NutritionRecipe", x => new { x.OwnerId, x.Kind, x.Id });
                    table.ForeignKey(
                        name: "FK_NutritionRecipe_TrainingRecords_OwnerId_Kind_Id",
                        columns: x => new { x.OwnerId, x.Kind, x.Id },
                        principalTable: "TrainingRecords",
                        principalColumns: new[] { "OwnerId", "Kind", "Id" },
                        onDelete: ReferentialAction.Cascade);
                });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "NutritionRecipe");

            migrationBuilder.DropColumn(
                name: "ServingKind",
                table: "NutritionProduct");

            migrationBuilder.DropColumn(
                name: "ServingsJson",
                table: "NutritionProduct");
        }
    }
}

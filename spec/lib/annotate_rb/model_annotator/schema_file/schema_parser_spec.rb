# frozen_string_literal: true

RSpec.describe AnnotateRb::ModelAnnotator::SchemaFile::SchemaParser do
  describe ".parse" do
    subject(:schema) { described_class.parse(schema_file) }

    let(:schema_file) { Tempfile.new(["schema", ".rb"]) }

    after { schema_file.unlink }

    context "with a simple table" do
      before do
        schema_file.write(<<~RUBY)
          ActiveRecord::Schema[7.0].define(version: 20240101120000) do
            create_table "users", force: :cascade do |t|
              t.string "email", null: false
              t.string "name", limit: 100
              t.integer "age", default: 0
              t.boolean "active", default: true
              t.datetime "created_at", null: false
              t.datetime "updated_at", null: false
            end
          end
        RUBY
        schema_file.rewind
      end

      it "extracts the migration version" do
        expect(schema.version).to eq(20240101120000)
      end

      it "knows the table exists" do
        expect(schema.table_exists?("users")).to be true
      end

      it "returns nil for an unknown table" do
        expect(schema.table("posts")).to be_nil
      end

      describe "the users table" do
        subject(:table) { schema.table("users") }

        it "has the right primary key" do
          expect(table.primary_key).to eq("id")
        end

        it "synthesizes the implicit id column" do
          id_col = table.columns.find { |c| c.name == "id" }
          expect(id_col).not_to be_nil
          expect(id_col.type).to eq(:bigint)
          expect(id_col.null).to be false
        end

        it "parses all columns" do
          names = table.columns.map(&:name)
          expect(names).to include("id", "email", "name", "age", "active", "created_at", "updated_at")
        end

        it "parses null constraint" do
          email = table.columns.find { |c| c.name == "email" }
          expect(email.null).to be false
        end

        it "parses limit" do
          name_col = table.columns.find { |c| c.name == "name" }
          expect(name_col.limit).to eq(100)
        end

        it "parses integer default" do
          age = table.columns.find { |c| c.name == "age" }
          expect(age.default).to eq(0)
        end

        it "parses boolean default" do
          active = table.columns.find { |c| c.name == "active" }
          expect(active.default).to be true
        end

        it "builds column_defaults hash" do
          expect(table.column_defaults["age"]).to eq(0)
          expect(table.column_defaults["email"]).to be_nil
        end
      end
    end

    context "with indexes" do
      before do
        schema_file.write(<<~RUBY)
          ActiveRecord::Schema[7.0].define(version: 1) do
            create_table "users", force: :cascade do |t|
              t.string "email", null: false
              t.bigint "account_id"
              t.index ["email"], name: "index_users_on_email", unique: true
              t.index ["account_id"], name: "index_users_on_account_id"
            end
          end
        RUBY
        schema_file.rewind
      end

      it "parses inline indexes" do
        table = schema.table("users")
        expect(table.indexes.size).to eq(2)
      end

      it "captures unique flag" do
        table = schema.table("users")
        email_idx = table.indexes.find { |i| i.name == "index_users_on_email" }
        expect(email_idx.unique).to be true
      end

      it "captures non-unique flag" do
        table = schema.table("users")
        account_idx = table.indexes.find { |i| i.name == "index_users_on_account_id" }
        expect(account_idx.unique).to be false
      end
    end

    context "with add_foreign_key" do
      before do
        schema_file.write(<<~RUBY)
          ActiveRecord::Schema[7.0].define(version: 1) do
            create_table "posts", force: :cascade do |t|
              t.bigint "user_id", null: false
            end

            add_foreign_key "posts", "users", column: "user_id", name: "fk_posts_user_id", on_delete: :cascade
          end
        RUBY
        schema_file.rewind
      end

      it "parses foreign keys" do
        table = schema.table("posts")
        expect(table.foreign_keys.size).to eq(1)
      end

      it "captures FK attributes" do
        fk = schema.table("posts").foreign_keys.first
        expect(fk.name).to eq("fk_posts_user_id")
        expect(fk.column).to eq("user_id")
        expect(fk.to_table).to eq("users")
        expect(fk.on_delete).to eq(:cascade)
      end
    end

    context "with add_check_constraint" do
      before do
        schema_file.write(<<~RUBY)
          ActiveRecord::Schema[7.0].define(version: 1) do
            create_table "users", force: :cascade do |t|
              t.integer "age"
            end

            add_check_constraint "users", "age >= 0", name: "check_age_non_negative"
          end
        RUBY
        schema_file.rewind
      end

      it "parses check constraints" do
        table = schema.table("users")
        expect(table.check_constraints.size).to eq(1)
      end

      it "captures constraint attributes" do
        constraint = schema.table("users").check_constraints.first
        expect(constraint.name).to eq("check_age_non_negative")
        expect(constraint.expression).to eq("age >= 0")
        expect(constraint.validated?).to be true
      end
    end

    context "with id: false" do
      before do
        schema_file.write(<<~RUBY)
          ActiveRecord::Schema[7.0].define(version: 1) do
            create_table "join_table", id: false, force: :cascade do |t|
              t.bigint "user_id", null: false
              t.bigint "role_id", null: false
            end
          end
        RUBY
        schema_file.rewind
      end

      it "does not add implicit id column" do
        table = schema.table("join_table")
        expect(table.columns.map(&:name)).not_to include("id")
      end

      it "sets primary_key to nil" do
        expect(schema.table("join_table").primary_key).to be_nil
      end
    end

    context "with uuid primary key" do
      before do
        schema_file.write(<<~RUBY)
          ActiveRecord::Schema[7.0].define(version: 1) do
            create_table "events", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
              t.string "name"
            end
          end
        RUBY
        schema_file.rewind
      end

      it "sets id column type to uuid" do
        id_col = schema.table("events").columns.find { |c| c.name == "id" }
        expect(id_col.type).to eq(:uuid)
      end

      it "handles lambda defaults gracefully (sets to nil)" do
        id_col = schema.table("events").columns.find { |c| c.name == "id" }
        expect(id_col.default).to be_nil
      end
    end

    context "with timestamps" do
      before do
        schema_file.write(<<~RUBY)
          ActiveRecord::Schema[7.0].define(version: 1) do
            create_table "articles", force: :cascade do |t|
              t.string "title"
              t.timestamps
            end
          end
        RUBY
        schema_file.rewind
      end

      it "expands timestamps into created_at and updated_at columns" do
        names = schema.table("articles").columns.map(&:name)
        expect(names).to include("created_at", "updated_at")
      end
    end

    context "with enable_extension and other no-op DSL" do
      before do
        schema_file.write(<<~RUBY)
          ActiveRecord::Schema[7.0].define(version: 1) do
            enable_extension "plpgsql"
            enable_extension "uuid-ossp"

            create_table "users", force: :cascade do |t|
              t.string "email"
            end
          end
        RUBY
        schema_file.rewind
      end

      it "parses successfully ignoring extensions" do
        expect(schema.table("users")).not_to be_nil
      end
    end

    context "with the older ActiveRecord::Schema.define style" do
      before do
        schema_file.write(<<~RUBY)
          ActiveRecord::Schema.define(version: 20230101) do
            create_table "widgets", force: :cascade do |t|
              t.string "name"
            end
          end
        RUBY
        schema_file.rewind
      end

      it "parses the version" do
        expect(schema.version).to eq(20230101)
      end

      it "parses the table" do
        expect(schema.table_exists?("widgets")).to be true
      end
    end

    context "with virtual columns" do
      before do
        schema_file.write(<<~RUBY)
          ActiveRecord::Schema[7.0].define(version: 1) do
            create_table "users", force: :cascade do |t|
              t.string "first_name"
              t.string "last_name"
              t.virtual "full_name", type: :string, as: "first_name || ' ' || last_name", stored: true
            end
          end
        RUBY
        schema_file.rewind
      end

      it "marks the column as virtual" do
        col = schema.table("users").columns.find { |c| c.name == "full_name" }
        expect(col.virtual?).to be true
      end

      it "stores the expression as default_function" do
        col = schema.table("users").columns.find { |c| c.name == "full_name" }
        expect(col.default_function).to eq("first_name || ' ' || last_name")
      end
    end

    context "with table comment" do
      before do
        schema_file.write(<<~RUBY)
          ActiveRecord::Schema[7.0].define(version: 1) do
            create_table "users", comment: "Stores user accounts", force: :cascade do |t|
              t.string "email"
            end
          end
        RUBY
        schema_file.rewind
      end

      it "captures the table comment" do
        expect(schema.table("users").comment).to eq("Stores user accounts")
      end
    end
  end
end

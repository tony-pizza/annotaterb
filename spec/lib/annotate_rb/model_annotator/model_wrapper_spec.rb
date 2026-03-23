# frozen_string_literal: true

RSpec.describe AnnotateRb::ModelAnnotator::ModelWrapper do
  include AnnotateTestHelpers

  describe "#columns" do
    subject { described_class.new(*args).columns }
    let(:args) { [klass, options] }

    let(:klass) do
      mock_class(:users,
        :id,
        [
          id_column,
          name_column
        ])
    end
    let(:id_column) { mock_column("id", :integer) }
    let(:name_column) { mock_column("name", :string, limit: 50) }

    context "with options[:ignore_columns]" do
      let(:options) { AnnotateRb::Options.new({ignore_columns: "(id|updated_at|created_at)"}) }

      it "should filter the columns set in option[:ignore_columns]" do
        is_expected.to contain_exactly(name_column)
      end
    end
  end

  describe "#max_schema_info_width" do
    subject { described_class.new(*args).max_schema_info_width }

    let(:args) { [klass, options] }
    let(:klass) do
      mock_class(:users,
        :id,
        [
          id_column,
          name_column
        ])
    end
    let(:id_column) { mock_column("id", :integer, comment: "") }
    let(:name_column) { mock_column("name", :string, comment: "[is commented]") }

    context "with options[:with_comment] and options[:with_column_comments] are true" do
      let(:options) do
        AnnotateRb::Options.new({
          with_comment: true,
          with_column_comments: true,
          format_rdoc: format_rdoc_option
        })
      end
      let(:with_comments_lentgh) { 2 }
      let(:rdoc_length) { options[:format_rdoc] ? 5 : 1 }
      let(:expect_length) { name_column.name.length + name_column.comment.length + with_comments_lentgh + rdoc_length }

      context "with options[:format_rdoc]" do
        let!(:format_rdoc_option) { true }

        it "should return the max width including the length of the comments and the length of the rdoc" do
          is_expected.to eq(expect_length)
        end
      end

      context "with options[:format_rdoc] is false" do
        let!(:format_rdoc_option) { false }

        it "should return the max width including the length of the comments" do
          is_expected.to eq(expect_length)
        end
      end
    end

    context "with options[:with_column_comments] is false" do
      let(:options) do
        AnnotateRb::Options.new({
          with_comment: true,
          with_column_comments: false,
          format_rdoc: format_rdoc_option
        })
      end
      let(:rdoc_length) { options[:format_rdoc] ? 5 : 1 }
      let(:expect_length) { name_column.name.length + rdoc_length }

      context "with options[:format_rdoc]" do
        let!(:format_rdoc_option) { true }

        it "should return the max width including the length of the rdoc" do
          is_expected.to eq(expect_length)
        end
      end

      context "with options[:format_rdoc] is false" do
        let!(:format_rdoc_option) { false }

        it "should return the max width" do
          is_expected.to eq(expect_length)
        end
      end
    end
  end

  describe "with schema_source option" do
    let(:schema_source) do
      col_id = AnnotateRb::ModelAnnotator::SchemaFile::ColumnInfo.new("id", :bigint, null: false, primary_key: true)
      col_email = AnnotateRb::ModelAnnotator::SchemaFile::ColumnInfo.new("email", :string, null: false, default: nil)
      col_age = AnnotateRb::ModelAnnotator::SchemaFile::ColumnInfo.new("age", :integer, null: true, default: 0)

      index = AnnotateRb::ModelAnnotator::SchemaFile::IndexInfo.new(
        name: "index_users_on_email", columns: ["email"], unique: true
      )
      fk = AnnotateRb::ModelAnnotator::SchemaFile::ForeignKeyInfo.new(
        to_table: "accounts", column: "account_id", name: "fk_users_account_id"
      )
      check = AnnotateRb::ModelAnnotator::SchemaFile::CheckConstraintInfo.new(
        name: "check_age", expression: "age >= 0"
      )
      table = AnnotateRb::ModelAnnotator::SchemaFile::TableSchema.new(
        name: "users",
        primary_key: "id",
        comment: "User accounts",
        columns: [col_id, col_email, col_age],
        indexes: [index],
        foreign_keys: [fk],
        check_constraints: [check]
      )

      AnnotateRb::ModelAnnotator::SchemaFile::SchemaDefinition.new(
        version: 20240101000000,
        tables: {"users" => table}
      )
    end

    let(:klass) { double("UserClass", table_name: "users", name: "User") }
    let(:options) { AnnotateRb::Options.new({schema_source: schema_source}) }
    let(:wrapper) { described_class.new(klass, options) }

    describe "#raw_columns" do
      it "returns columns from the schema source" do
        expect(wrapper.raw_columns.map(&:name)).to contain_exactly("id", "email", "age")
      end
    end

    describe "#primary_key" do
      it "returns the primary key from the schema source" do
        expect(wrapper.primary_key).to eq("id")
      end
    end

    describe "#table_exists?" do
      it "returns true when the table is in the schema" do
        expect(wrapper.table_exists?).to be true
      end

      it "returns false when the table is not in the schema" do
        klass_missing = double("MissingClass", table_name: "nonexistent", name: "Missing")
        expect(described_class.new(klass_missing, options).table_exists?).to be false
      end
    end

    describe "#table_comment" do
      it "returns the table comment from the schema source" do
        expect(wrapper.table_comment).to eq("User accounts")
      end
    end

    describe "#column_defaults" do
      it "returns a hash of column defaults from the schema source" do
        expect(wrapper.column_defaults["age"]).to eq(0)
        expect(wrapper.column_defaults["email"]).to be_nil
      end
    end

    describe "#retrieve_indexes_from_table" do
      it "returns indexes from the schema source" do
        indexes = wrapper.retrieve_indexes_from_table
        expect(indexes.size).to eq(1)
        expect(indexes.first.name).to eq("index_users_on_email")
        expect(indexes.first.unique).to be true
      end
    end

    describe "#foreign_keys" do
      it "returns foreign keys from the schema source" do
        fks = wrapper.foreign_keys
        expect(fks.size).to eq(1)
        expect(fks.first.name).to eq("fk_users_account_id")
        expect(fks.first.to_table).to eq("accounts")
      end
    end

    describe "#check_constraints" do
      it "returns check constraints from the schema source" do
        constraints = wrapper.check_constraints
        expect(constraints.size).to eq(1)
        expect(constraints.first.name).to eq("check_age")
        expect(constraints.first.expression).to eq("age >= 0")
      end
    end

    describe "#supports_foreign_keys?" do
      it "returns true when schema source has foreign keys" do
        expect(wrapper.supports_foreign_keys?).to be true
      end
    end

    describe "#supports_check_constraints?" do
      it "returns true when schema source has check constraints" do
        expect(wrapper.supports_check_constraints?).to be true
      end
    end

    describe "#migration_version" do
      context "when include_version is true" do
        let(:options) { AnnotateRb::Options.new({schema_source: schema_source, include_version: true}) }

        it "returns the schema file version" do
          expect(wrapper.migration_version).to eq(20240101000000)
        end
      end

      context "when include_version is false" do
        let(:options) { AnnotateRb::Options.new({schema_source: schema_source, include_version: false}) }

        it "returns 0" do
          expect(wrapper.migration_version).to eq(0)
        end
      end
    end

    describe "#database_name" do
      it "returns nil (no database connection in schema-file mode)" do
        expect(wrapper.database_name).to be_nil
      end
    end

    describe "#connection" do
      it "returns nil (no database connection in schema-file mode)" do
        expect(wrapper.connection).to be_nil
      end
    end
  end

  describe "#retrieve_indexes_from_table" do
    subject { described_class.new(*args).retrieve_indexes_from_table }
    let(:args) { [klass, options] }

    let(:klass) do
      mock_class(
        table_name,
        :id,
        [
          id_column,
          name_column
        ],
        [
          index
        ]
      )
    end

    let(:table_name) { :users }
    let(:table_name_prefix) { nil }

    let(:id_column) { mock_column("id", :integer) }
    let(:name_column) { mock_column("name", :string, limit: 50) }

    let(:index) { mock_index("index_users_on_name") }
    let(:options) { AnnotateRb::Options.new }

    before do
      allow(klass).to receive(:table_name_prefix).and_return(table_name_prefix)
    end

    it "should return the indexes from the table" do
      is_expected.to contain_exactly(index)
    end

    context "when indexes not found and table_name_prefix is specified" do
      let(:table_name) { "prefix_users" }
      let(:table_name_prefix) { "prefix_" }

      before do
        allow(klass.connection).to receive(:indexes).with(table_name).and_return([])
      end

      it "should try to search indexes in table_name without prefix" do
        expect(subject).to contain_exactly(index)
        expect(klass.connection).to have_received(:indexes).with("users")
      end

      context "when table_name_prefix specified as symbol" do
        let(:table_name_prefix) { :prefix_ }

        it "should correct works as for string" do
          expect(subject).to contain_exactly(index)
          expect(klass.connection).to have_received(:indexes).with("users")
        end
      end

      context "when indexes were not found and connection raises an ActiveRecord::StatementInvalid error" do
        before do
          allow(klass.connection).to receive(:indexes).with("users")
            .and_raise(ActiveRecord::StatementInvalid)
        end

        it "should rescue it with empty array" do
          expect(subject).to eq([])
        end
      end
    end
  end
end
